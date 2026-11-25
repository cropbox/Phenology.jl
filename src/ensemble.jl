function _active_members(members, start, stop)
    for pair in members
        pair isa Pair && first(pair) isa PhenologyModel ||
            throw(ArgumentError("ensemble members must be model => weight pairs"))
        model, weight = pair
        weight isa Real && isfinite(weight) && weight >= 0 ||
            throw(ArgumentError("ensemble weights must be finite, nonnegative numbers"))
        model.calendar.init' == start && model.calendar.last' == stop ||
            throw(ArgumentError("ensemble members must share the parent's season boundaries"))
    end
    active = filter(p -> last(p) > 0, members)
    isempty(active) && throw(ArgumentError("an ensemble needs at least one positive-weight member"))
    active
end

function _weighted_mean(f, members)
    # Rescaling leaves the mean unchanged even when the sum of raw weights overflows.
    scale = maximum(last, members)
    weight(p) = last(p) / scale
    sum(p -> f(first(p)) * weight(p), members) / sum(weight, members)
end

"""
    WeightedEnsemble

A Cropbox system mixin for a weighted mean of first event times. Declare each
child as a named system and override `members` with a preserved tuple of
`child => weight` pairs. Use ordinary scalar parameters for adjustable weights;
weights need not sum to one. Children and weights are fixed for one run.

Only positive-weight members count towards `n_members` and `n_reached`;
`weight_coverage` is the fraction of their original weight that has reached.
By default all must reach. With `require_all = false`, remaining members may
be dropped and the weights renormalized **at the season horizon**, not before.
No arrivals means no prediction. `dos` is the weighted season day;
`event_time` is its local timestamp (missing before a prediction, rounded to
the nearest millisecond), and `doy` is its civil day of year. `time` and
`date` are still the simulation clock, not the weighted event.

For example, `members(a, b, w) => (a => w, b => 1 - w) ~ preserve::Tuple`
combines two named children. Inspect their original states with targets such
as `"a.dos"` or `"b.forcing"`. Use [`HourlyMember`](@ref) for a child on an
hourly clock inside a coarser parent.
"""
@system WeightedEnsemble(PhenologyModel, Controller) <: PhenologyModel begin
    members     => ()   ~ preserve::Tuple
    require_all => true ~ flag(parameter)
    active_members(members, t0 = calendar.init, t1 = calendar.last) => begin
        Phenology._active_members(members, t0, t1)
    end ~ preserve::Tuple
    n_members(m = active_members) => length(m)                              ~ preserve::int
    n_reached(m = active_members) => count(p -> isfinite(first(p).dos'), m) ~ track::int
    weight_coverage(m = active_members) => begin
        Phenology._weighted_mean(child -> isfinite(child.dos'), m)
    end ~ track
    reached(n = n_reached, n_members, require_all, last = calendar.stop) => begin
        n == n_members || (!require_all && last && n > 0)
    end ~ flag
    day_of_season(m = active_members, reached): dos => begin
        if reached
            arrived = filter(p -> isfinite(first(p).dos'), m)
            Phenology._weighted_mean(child -> child.dos', arrived)
        else
            NaN * u"d"
        end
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

# Cropbox 0.4.3 omits missing scalar cells, losing the timestamp column for
# an unreached season and preventing it from stacking with a reached season.
Cropbox.extractable(s::WeightedEnsemble, p) =
    ismissing(last(p)) || @invoke Cropbox.extractable(s::Cropbox.System, p::Any)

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
