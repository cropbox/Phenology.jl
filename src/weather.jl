function _milliseconds(value, name; precision = Millisecond)
    milliseconds = try
        period = convert(precision, value)
        Dates.value(convert(Millisecond, period))
    catch err
        err isa InterruptException && rethrow()
        nothing
    end
    if isnothing(milliseconds)
        unit = lowercase(string(nameof(precision)))
        throw(ArgumentError(
            "$name must be a finite duration with time units, representable in whole $(unit)s",
        ))
    end
    milliseconds > 0 || throw(ArgumentError("$name must be positive"))
    milliseconds
end

function _timestamps(table)
    columns = propertynames(table)
    :date in columns || :time in columns || throw(ArgumentError(
        "temperature data must contain :date (Date) or :time (DateTime/ZonedDateTime)",
    ))
    if :date in columns
        any(ismissing, table.date) && throw(ArgumentError("temperature data contains a missing date"))
        all(date -> date isa Date, table.date) || throw(ArgumentError(
            "every :date value must be a Date; put full timestamps in :time",
        ))
    end
    :time in columns || return DateTime.(table.date)

    times = table.time
    any(ismissing, times) && throw(ArgumentError("temperature data contains a missing time"))
    all(time -> time isa DateTime, times) || all(time -> time isa ZonedDateTime, times) ||
        throw(ArgumentError(":time values must consistently be DateTime or ZonedDateTime"))
    :date in columns && table.date != Date.(times) && throw(ArgumentError(
        "temperature :date must equal Date.(time) when both columns are supplied",
    ))
    collect(times)
end

function _celsius(value, label)
    ismissing(value) && return missing, :missing_input
    temperature = try
        Float64(Cropbox.deunitfy(Cropbox.unitfy(value, u"°C"), u"°C"))
    catch error
        throw(ArgumentError(
            "temperature at $label cannot be interpreted in degrees Celsius: " *
            sprint(showerror, error),
        ))
    end
    isfinite(temperature) || return missing, :nonfinite
    temperature > -273.15 || throw(ArgumentError(
        "temperature at $label must be above absolute zero",
    ))
    temperature, missing
end

function _weather_table(timestamps, temperature, reasons; metadata...)
    coordinate = eltype(timestamps) <: Date ? :date : :time
    DataFrame(;
        coordinate => timestamps,
        temperature = Vector{Union{Missing, Float64}}(temperature),
        status = ifelse.(ismissing.(temperature), :missing, :present),
        source_status = Vector{Union{Missing, Symbol}}(reasons),
        metadata...,
    )
end
