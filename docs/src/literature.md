# Model sources

Several models follow the equations and Python implementation compared by [Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003). The [model guide](models.md) gives each implementation's time step and parameterization. The calendar baseline here, `FixedDelay`, measures time from season start rather than averaging calendar days of year.

## Heat accumulation

- **Degree-days (`GD`, `GDD`).** [McMaster & Wilhelm (1997)](https://doi.org/10.1016/S0168-1923(97)00027-0) and [Bonhomme (2000)](https://doi.org/10.1016/S1161-0301(00)00058-7) explain degree-day conventions, not the exact cap used here.
- **Temperature response.** [Fu et al. (2012)](https://doi.org/10.1016/j.ecolmodel.2012.01.010) compare forcing models. [Yin et al. (1995)](https://doi.org/10.1016/0168-1923(95)02236-Q) and [Yan & Hunt (1999)](https://doi.org/10.1006/anbo.1999.0955) describe cardinal-temperature curves; [Hur et al. (2014)](https://doi.org/10.1002/joc.3839) describe standard-temperature forcing.
- **Moving window (`TP`).** The temperature-only variant follows Fu et al. and Yun et al. The cumulative minimum-duration rule (`MPTS`) is different; no primary paper has been identified for that exact variant.

## Chilling and forcing

- **Budbreak and bloom (`CF`, `BudbreakBloom`).** See [Cesaraccio et al. (2004)](https://doi.org/10.1016/j.agrformet.2004.03.002) and [Chung et al. (2011)](https://doi.org/10.1371/journal.pone.0027439) for the biological lineage. The simplified signed response appears in the [peak-bloom teaching implementation](https://github.com/tomyun/peak-bloom-prediction).
- **Sequential and parallel models.** See [Landsberg (1974)](https://doi.org/10.1093/oxfordjournals.aob.a084891), [Hänninen (1990)](https://doi.org/10.14214/aff.7660), [Kramer (1994)](https://doi.org/10.2307/2404609) and Fu et al. Related implementations include [phenor](https://doi.org/10.1111/2041-210X.12970) and [pyPhenology](https://doi.org/10.21105/joss.00827).
- **Alternating (`AM`).** Chill changes the heat requirement in [Cannell & Smith (1983)](https://doi.org/10.2307/2403139) and [Murray et al. (1989)](https://doi.org/10.2307/2404093).
- **Unified family (`UF`, `UC`, `UN`).** [Chuine (2000)](https://doi.org/10.1006/jtbi.2000.2178) provides the common framework. UniForc uses heat alone; UniChill gates it on chill; Unified also uses chill at a fixed cutoff.
- **PhenoFlex (`PF`).** [Luedeling et al. (2021)](https://doi.org/10.1016/j.agrformet.2021.108491) and the authors' [chillR](https://cran.r-project.org/package=chillR) implementation supply the hourly reference.
