function _active_votes(votes, aggregation)
    aggregation in (:mean, :median) || throw(ArgumentError("aggregation must be :mean or :median"))
    all(votes) do (_, w)
        w isa Real && isfinite(w) && w >= 0
    end || throw(ArgumentError("ensemble weights must be finite, nonnegative numbers"))
    active = filter(p -> last(p) > 0, votes)
    isempty(active) && throw(ArgumentError("an ensemble needs at least one positive-weight member"))
    aggregation == :median && !allequal(last, active) &&
        throw(ArgumentError(":median requires equal positive weights; use zero to exclude a member"))
    active
end

function _active_members(members, start, stop, aggregation)
    seen = Base.IdSet{PhenologyModel}()
    for pair in members
        pair isa Pair && first(pair) isa PhenologyModel ||
            throw(ArgumentError("ensemble members must be model => weight pairs"))
        model = first(pair)
        model in seen && throw(ArgumentError("the same member instance cannot appear twice; adjust its weight instead"))
        push!(seen, model)
        model.calendar.init' == start && model.calendar.last' == stop ||
            throw(ArgumentError("ensemble members must share the parent's season boundaries"))
    end
    _active_votes(members, aggregation)
end

function _weighted_mean(f, members; bounds = nothing)
    # Rescaling leaves the mean unchanged even when the sum of raw weights overflows.
    scale = maximum(last, members)
    weight(p) = last(p) / scale
    total = sum(weight, members)
    value = sum(p -> f(first(p)) * weight(p), members) / total
    isnothing(bounds) && return value
    lo, hi = bounds
    # Recenter at the crossed endpoint; clipping would discard small interior votes.
    offset(g) = sum(p -> g(f(first(p))) * (weight(p) / total), members)
    value < lo && return lo + offset(x -> x - lo)
    value > hi && return hi - offset(x -> hi - x)
    value
end

function _ensemble_day(day, active, aggregation, require_all)
    arrived = filter(p -> isfinite(day(first(p))), active)
    if isempty(arrived) || (require_all && length(arrived) != length(active))
        return NaN * u"d"
    end
    aggregation == :median && return median(day(first(p)) for p in arrived)
    bounds = extrema(p -> day(first(p)), arrived)
    _weighted_mean(day, arrived; bounds)
end

"""
    reweight(events, members; require_all = true) -> predict

Prepare named member `dos` columns for repeated weight trials without rerunning
the models. Rows are seasons, in their original order. `members` is a tuple or
vector of distinct column names; other columns are ignored. Values are numeric
season days (starting at one) or equivalent Unitful durations, on the same
season origin within each row. A `NaN` is a known non-arrival only if that
row has `at_horizon = true` (project `calendar.stop` when calling `estimate`).

`predict(weights; aggregation = :mean)` returns a vector of season days under
the same voting rules as [`EnsembleModel`](@ref). Supply one named weight per
member, in any order, or omit weights for equal votes. The prepared values are
a snapshot; regenerate member predictions if their weather, fits or season change.

```julia
predict = reweight(events, (:gd, :pf))
predict((gd = 3, pf = 1))        # weighted mean
predict(; aggregation = :median)  # ordinary median
```
"""
function reweight(events::AbstractDataFrame, members::Union{Tuple{Vararg{Symbol}}, AbstractVector{Symbol}};
    require_all::Bool = true)
    labels = Tuple(members)
    !isempty(labels) && allunique(labels) || throw(ArgumentError("supply distinct, nonempty member names"))
    columns = map(labels) do m
        hasproperty(events, m) || throw(ArgumentError("member column $m is missing"))
        col = events[!, m]
        all(v -> v isa Number && !(v isa Bool) && Cropbox.deunitfy(v) isa Real, col) ||
            throw(ArgumentError("member $m must contain numeric season days or NaN"))
        Cropbox.unitfy(col, u"d")
    end
    days = hcat(columns...)
    horizons = hasproperty(events, :at_horizon) ? events.at_horizon : nothing
    for (i, row) in enumerate(eachrow(days))
        all(d -> isnan(d) || (isfinite(d) && d >= 1u"d"), row) ||
            throw(ArgumentError("member dates must be finite season days or NaN (day 1 or later) at row $i"))
        all(isfinite, row) || (!isnothing(horizons) && horizons[i] === true) || throw(ArgumentError(
            "incomplete member predictions at row $i: a non-arrival needs at_horizon = true from calendar.stop",
        ))
    end
    equal = NamedTuple{labels}(map(_ -> 1, labels))
    function predict(weights::NamedTuple = equal; aggregation = :mean)
        issetequal(keys(weights), labels) || throw(ArgumentError("supply one weight per named member"))
        active = _active_votes([i => weights[m] for (i, m) in pairs(labels)], aggregation)
        [_ensemble_day(i -> row[i], active, aggregation, require_all) for row in eachrow(days)]
    end
end

"""
    EnsembleModel

A Cropbox system that combines members' first event times in elapsed season days.
Declare the parent as `@system MyTeam(EnsembleModel) <: EnsembleModel`:
the mixin supplies equations and the supertype identifies an ensemble.
Declare named children and override `members` with a preserved tuple of
`child => weight` pairs. Each instance gets one entry; independent fits of
the same model are allowed. Members and weights are fixed for one run.

The default `aggregation = :mean` uses relative weights (equal weights give
the ordinary mean). With `:median`, positive weights must be equal; for an
even number of arrivals, take the midpoint of the two central events.
A zero weight excludes a vote under either rule.

Only positive-weight members count towards `n_members` and `n_reached`;
`weight_coverage` is the fraction of their original weight that has reached.
By default all must reach. With `require_all = false`, aggregate the available
events **at the season horizon**, not before. No arrivals means no prediction.
`dos` is the combined season day;
`event_time` is its local timestamp (missing before a prediction, rounded to
the nearest millisecond), and `doy` is its civil day of year. `time` and
`date` are still the simulation clock, not the combined event.

For example, `members(a, b, w) => (a => w, b => 1 - w) ~ preserve::Tuple`
combines two named children. Inspect their original states with targets such
as `"a.dos"` or `"b.forcing"`. Use [`HourlyMember`](@ref) for a child on an
hourly clock inside a coarser parent.
"""
@system EnsembleModel(PhenologyModel, Controller) <: PhenologyModel begin
    members     => ()    ~ preserve::Tuple
    aggregation => :mean ~ preserve::sym(parameter)
    require_all => true  ~ flag(parameter)
    active_members(members, t0 = calendar.init, t1 = calendar.last, aggregation) => begin
        Phenology._active_members(members, t0, t1, aggregation)
    end ~ preserve::Tuple
    n_members(m = active_members) => length(m)                              ~ preserve::int
    n_reached(m = active_members) => count(p -> isfinite(first(p).dos'), m) ~ track::int
    weight_coverage(m = active_members) => begin
        Phenology._weighted_mean(child -> isfinite(child.dos'), m)
    end ~ track
    reached(n = n_reached, n_members, require_all, last = calendar.stop) => begin
        n == n_members || (!require_all && last && n > 0)
    end ~ flag
    day_of_season(m = active_members, reached, aggregation, require_all): dos => begin
        reached ? Phenology._ensemble_day(child -> child.dos', m, aggregation, require_all) : NaN * u"d"
    end ~ track(u"d")
    event_time(dos, t0 = calendar.init) => begin
        if isfinite(dos)
            t0 + Phenology.Millisecond(round(Int, Cropbox.deunitfy(dos - 1u"d", u"ms")))
        else
            missing
        end
    end ~ track::{datetime|_}
    day_of_year(t = event_time): doy => begin
        ismissing(t) ? NaN : Phenology.dayofyear(t)
    end ~ track(u"d")
end

@system MemberHourClock(Clock) <: Clock begin
    step => 1 ~ preserve::rational(u"hr")
end
@system MemberHourContext(Context) <: Context begin
    context       ~ <:Context(override)
    clock(config) ~ ::MemberHourClock
end
@system MemberHourCalendar{Context => MemberHourContext}(Calendar) <: Calendar

"""
    HourlyMember

Mixin for a child that must update every hour inside a coarser parent.
Compose it after the original model, then declare the child with
`child(parent = context, config) ~ ::ChildType`. Parent steps must be whole
hours. The child uses its own hourly weather, even though the parent samples
its outputs only at parent clock boundaries.
"""
@system HourlyMember begin
    config                            ~ ::Config(override)
    parent                            ~ <:Context(override)
    context(context = parent, config) ~ ::MemberHourContext(context)
    calendar(context)                 ~ ::MemberHourCalendar
    parent_step_valid(dt = parent.clock.step) => begin
        isinteger(Cropbox.deunitfy(dt, u"hr")) && dt >= 1u"hr" ||
            throw(ArgumentError("an hourly ensemble member requires a parent step of whole hours"))
        true
    end ~ preserve::bool
end
