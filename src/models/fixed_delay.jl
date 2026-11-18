"""
    FixedDelay

Weather-free baseline: a fitted delay from the season start, not a fixed day of
year. `De` is the whole-day event delay. Changing the season start therefore
changes the prediction even when `De` is held fixed.

# Provenance

Native Phenology baseline, serving the null-model role used by
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003).
Unlike their mean-DOY baseline, it is anchored to each season's start.
"""
@system FixedDelay(PhenologyModel, Controller) <: PhenologyModel begin
    elapsed         => 1   ~ accumulate(u"d")
    event_delay: De => 100 ~ preserve::int(parameter, round, u"d")
    parameters_valid(De) => begin
        isfinite(De) && De >= 0u"d"
    end ~ preserve::bool

    reached(parameters_valid, D = elapsed, De) => parameters_valid && D >= De ~ flag
end
