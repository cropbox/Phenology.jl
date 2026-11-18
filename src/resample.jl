function _resample_reason(table, index, fallback)
    :source_status in propertynames(table) || return fallback
    reason = table[index, :source_status]
    ismissing(reason) && return fallback
    reason isa Symbol ? reason : Symbol(string(reason))
end

function _resample_reason(reasons)
    values = unique(Symbol[reason for reason in reasons if !ismissing(reason)])
    isempty(values) && return missing
    length(values) == 1 ? only(values) : :multiple_missing
end

function _resample_fill!(temperature, filled, method, source_ms, maxgap_ms)
    method == :none && return
    last_index = length(temperature)
    index = 1
    while index <= last_index
        if !ismissing(temperature[index])
            index += 1
            continue
        end

        first_missing = index
        while index <= last_index && ismissing(temperature[index])
            index += 1
        end
        last_missing = index - 1
        gap_length = last_missing - first_missing + 1
        !isnothing(maxgap_ms) && gap_length * source_ms > maxgap_ms && continue

        left = first_missing > 1 ? first_missing - 1 : nothing
        right = index <= last_index ? index : nothing
        isnothing(left) && isnothing(right) && continue
        method in (:linear, :previous) && isnothing(left) && continue
        method in (:linear, :next) && isnothing(right) && continue

        for missing_index in first_missing:last_missing
            temperature[missing_index] = if method == :linear
                fraction = (missing_index - left) / (gap_length + 1)
                temperature[left] + (temperature[right] - temperature[left]) * fraction
            else
                selected = if method == :previous || isnothing(right)
                    left
                elseif method == :next || isnothing(left)
                    right
                else
                    missing_index - left <= right - missing_index ? left : right
                end
                temperature[selected]
            end
            filled[missing_index] = true
        end
    end
end

"""
    resample(weather, support; update = support, source_step = nothing,
             interpolate = :none, maxgap = nothing, upsample = :hold) -> DataFrame

Compute left-labelled block means over `support`, emitted every `update`.
Intervals accept Dates periods or Unitful quantities. For example,
`resample(hourly, 6u"hr"; update = 1u"hr")` holds six-hour means on an hourly grid.

Missing values are never skipped in a mean. `interpolate` reconstructs source
gaps before aggregation: `:none`, `:linear`, `:nearest`, `:previous`, or
`:next`. The default rejects missing timestamps but retains missing values.
`maxgap` limits a consecutive missing run by duration; longer runs and edges
unsupported by the method remain missing. Specify `source_step` when the
smallest observed interval does not identify the intended cadence.

For `update < support`, `upsample` chooses `:hold`, `:linear`, or
`:nearest`. Hold uses only the current block; linear and nearest may use the
next block. A block mean still requires its entire support window, so even
hold is not a real-time forecast at the block's left label. Nearest ties select
the earlier block. Without a following block, the final value is held to the
last available source timestamp.

Support must be a whole number of source intervals, update must divide support,
and source/update intervals must divide one another. The source must form
complete blocks. Support cannot be finer than the source; use a finer `update`
for reconstruction.

Input uses `date::Date` or `time::DateTime`/`ZonedDateTime`, as in
[`TemperatureInput`](@ref). Date-only input retains `date` when all output
boundaries are midnight; a finer grid becomes `time::DateTime`. Timestamp
input always returns `time`, preserving its timezone even for daily means.
No civil-day grouping or timezone conversion is performed: support and update
are elapsed durations, including across DST.

Returns that coordinate, numeric Celsius `temperature`, and:

- `status`: `:present` or `:missing`;
- `source_status`: the original reason for any contributing source gap;
- `resample_status`: `:observed`, `:aggregated`, `:interpolated`,
  `:held`, `:nearest`, or `:missing`.

Chained transformations retain gap provenance; identity resampling also retains
the prior reconstruction status. Constant metadata columns survive, but varying
extra columns require one-series-at-a-time processing. Record support, update,
and reconstruction policies with a fit; they do not imply parameter portability.
"""
function resample(
    weather,
    support;
    update = support,
    source_step = nothing,
    interpolate = :none,
    maxgap = nothing,
    upsample = :hold,
)
    interpolate in (:none, :linear, :nearest, :previous, :next) ||
        throw(ArgumentError(
            "interpolate must be :none, :linear, :nearest, :previous, or :next",
        ))
    upsample in (:hold, :linear, :nearest) || throw(ArgumentError(
        "upsample must be :hold, :linear, or :nearest",
    ))
    !isnothing(maxgap) && interpolate == :none && throw(ArgumentError(
        "maxgap requires an interpolation method",
    ))

    table = DataFrame(weather)
    :temperature in propertynames(table) || throw(ArgumentError(
        "temperature data must contain a :temperature column",
    ))
    nrow(table) >= 2 || throw(ArgumentError(
        "at least two temperature rows are required to infer a time range",
    ))

    timestamps = _timestamps(table)
    order = sortperm(timestamps)
    table = table[order, :]
    timestamps = timestamps[order]

    differences = Dates.value.(diff(timestamps))
    any(<=(0), differences) && throw(ArgumentError(
        "temperature timestamps must be unique",
    ))
    source_ms = isnothing(source_step) ?
                minimum(differences) :
                _milliseconds(source_step, "source_step")
    all(difference -> iszero(rem(difference, source_ms)), differences) ||
        throw(ArgumentError(
            "temperature timestamp intervals must be integer multiples of source_step",
        ))
    interpolate == :none && !all(==(source_ms), differences) &&
        throw(ArgumentError(
            "temperature timestamps must have one uniform source interval; " *
            "select interpolate or provide a complete grid",
        ))

    support_ms = _milliseconds(support, "support")
    update_ms = _milliseconds(update, "update")
    maxgap_ms = isnothing(maxgap) ? nothing :
                _milliseconds(maxgap, "maxgap")
    support_ms >= source_ms || throw(ArgumentError(
        "support cannot be shorter than the source interval",
    ))
    iszero(rem(support_ms, source_ms)) || throw(ArgumentError(
        "support must be an integer multiple of the source interval",
    ))
    iszero(rem(support_ms, update_ms)) || throw(ArgumentError(
        "update must divide support",
    ))
    commensurate = update_ms >= source_ms ?
        iszero(rem(update_ms, source_ms)) :
        iszero(rem(source_ms, update_ms))
    commensurate || throw(ArgumentError(
        "update and the source interval must be integer multiples of one another",
    ))

    regular_time = collect(first(timestamps):Millisecond(source_ms):last(timestamps))
    source_temperature = Vector{Union{Missing, Float64}}(missing, length(regular_time))
    source_reason = Vector{Union{Missing, Symbol}}(fill(:absent, length(regular_time)))
    source_operation = fill(:observed, length(regular_time))
    filled = falses(length(regular_time))
    for (row, timestamp) in enumerate(timestamps)
        index = div(Dates.value(timestamp - first(timestamps)), source_ms) + 1
        value, reason = _celsius(table[row, :temperature], timestamp)
        source_temperature[index] = value
        source_reason[index] = _resample_reason(table, row, reason)
        if :resample_status in propertynames(table)
            operation = table[row, :resample_status]
            ismissing(operation) || (source_operation[index] = Symbol(operation))
            filled[index] = source_operation[index] == :interpolated
        end
    end
    _resample_fill!(source_temperature, filled, interpolate, source_ms, maxgap_ms)

    rows_per_block = div(support_ms, source_ms)
    iszero(rem(length(regular_time), rows_per_block)) || throw(ArgumentError(
        "temperature data must contain complete support blocks from its first timestamp",
    ))
    blocks = map(1:rows_per_block:length(regular_time)) do first_index
        indices = first_index:(first_index + rows_per_block - 1)
        value = sum(@view source_temperature[indices]) / rows_per_block
        reason = _resample_reason(@view source_reason[indices])
        operation = ismissing(value) ? :missing :
            any(@view filled[indices]) ? :interpolated :
            rows_per_block == 1 ? source_operation[first_index] : :aggregated
        (value, reason, operation)
    end

    output_time = collect(first(timestamps):Millisecond(update_ms):last(timestamps))
    values = map(output_time) do timestamp
        block, offset = divrem(Dates.value(timestamp - first(timestamps)), support_ms)
        index = block + 1
        value, reason, operation = blocks[index]
        iszero(offset) && return (value, reason, operation)

        if upsample == :hold || index == length(blocks)
            return (value, reason, ismissing(value) ? :missing : :held)
        elseif upsample == :nearest
            selected = 2 * offset <= support_ms ? index : index + 1
            value, reason, _ = blocks[selected]
            return (value, reason, ismissing(value) ? :missing : :nearest)
        end

        next_value, next_reason, _ = blocks[index + 1]
        reason = _resample_reason((reason, next_reason))
        if ismissing(value) || ismissing(next_value)
            return (missing, ismissing(reason) ? :missing_neighbor : reason, :missing)
        end
        value += (next_value - value) * (offset / support_ms)
        (value, reason, :interpolated)
    end

    dates = :time ∉ propertynames(table) && all(==(Time(0)), Time.(output_time)) ?
        Date.(output_time) : output_time
    output = _weather_table(
        dates, first.(values), getindex.(values, 2);
        resample_status = getindex.(values, 3),
    )

    metadata = setdiff(propertynames(table), (
        :date, :time, :temperature, :status, :source_status, :resample_status,
    ))
    for column in metadata
        column_values = table[!, column]
        all(value -> isequal(value, first(column_values)), column_values) ||
            throw(ArgumentError(
                "column $(repr(column)) varies; resample one series at a time",
            ))
        output[!, column] = fill(first(column_values), nrow(output))
    end
    output
end
