function _milliseconds(value, name)
    milliseconds = try
        Dates.value(convert(Millisecond, value))
    catch error
        throw(ArgumentError(
            "$name cannot be represented in milliseconds: " * sprint(showerror, error),
        ))
    end
    milliseconds > 0 || throw(ArgumentError("$name must be positive"))
    milliseconds
end

function _timestamps(table, date_column = :date, time_column = :time)
    columns = propertynames(table)
    date_column in columns || throw(ArgumentError(
        "temperature data must contain a $(repr(date_column)) column",
    ))
    dates = table[!, date_column]
    any(ismissing, dates) && throw(ArgumentError("temperature data contains a missing date"))

    if all(date -> date isa Date, dates)
        time_column in columns || return DateTime.(dates), :date
        times = table[!, time_column]
        all(time -> time isa Time, times) || throw(ArgumentError(
            "every $(repr(time_column)) value must be a Dates.Time",
        ))
        return DateTime.(dates, times), :split
    end
    style = all(date -> date isa DateTime, dates) ? :datetime :
        all(date -> date isa ZonedDateTime, dates) ? :zoned : nothing
    isnothing(style) && throw(ArgumentError(
        "$(repr(date_column)) values must consistently be Date, DateTime, or ZonedDateTime",
    ))
    time_column in columns && throw(ArgumentError(
        "a $(repr(time_column)) column cannot accompany timestamps in $(repr(date_column))",
    ))
    collect(dates), style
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

function _weather_table(timestamps, temperature, reasons; split = false, metadata...)
    table = DataFrame(;
        date = split ? Date.(timestamps) : timestamps,
        temperature = Vector{Union{Missing, Float64}}(temperature),
        status = ifelse.(ismissing.(temperature), :missing, :present),
        source_status = Vector{Union{Missing, Symbol}}(reasons),
        metadata...,
    )
    split && insertcols!(table, 2, :time => Time.(timestamps))
    table
end
