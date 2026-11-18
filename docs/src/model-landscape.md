# Model landscape and expansion roadmap

Phenology.jl currently covers a focused collection of temperature-driven event
models: 18 daily-reference systems and an hourly-reference `PhenoFlex`. That is
a useful initial pool, but it is not yet a general catalogue of plant
phenology. This document maps the current formula lineages to the larger
process-model landscape and defines an expansion order that preserves formula
identity, forcing resolution, and biological stage semantics.

The roadmap is deliberately model-centred. Cropbox already supplies generic
simulation, calibration, evaluation, and visualization machinery. New package
work should add phenology equations, state transitions, and forcing adapters
rather than duplicate those engines. Study manifests and experimental sampling
remain research-script concerns for now.

## Current coverage

The default implementation contract uses one unique, finite daily mean air
temperature above absolute zero for each civil date. `PhenoFlex` instead uses
the same driver with hourly timestamps and a one-hour clock. Event time is
always a clock boundary, not an interpolation within the supplied interval.
The abbreviated forcing and chilling systems preserve the formula lineage of
the multi-model comparison by
[Yun et al. (2017)](https://doi.org/10.1016/j.ecolmodel.2017.08.003), but the
daily implementations are not a claim of unchanged source execution or fitted
parameters.

| Family | Current systems | Process represented | Main limitation |
|---|---|---|---|
| null/reference | `FixedDelay` | one fitted or supplied calendar offset | no environmental response |
| season-relative forcing | `CappedDegreeDay`/`GDD`, `MinimumPeriodThermalSum`/`MPTS` | capped degree-days or a minimum-period thermal sum after a delayed start | temperature-only; notebook-specific formula identities |
| Yun forcing-only | `DegreeDay`/`GD`, `SigmoidForcing`/`SF`, `BetaForcing`/`BF`, `StandardTemperature`/`DTS`, `ThermalPeriod`/`TP` | linear, sigmoid, beta, Arrhenius, or rolling-window thermal response from a year-relative start | daily rewrites require recalibration; response diversity is not process diversity |
| direct chill-to-force | `TwoStageChillingForcing` | signed linear chilling followed by positive forcing | distinct tutorial lineage, not Yun `CF` |
| Yun chilling/forcing | `ThreeStageChillingForcing`/`CF`, `BetaSequential`/`SM`, `BetaParallel`/`PM`, `Alternating`/`AM` | phase-safe three-stage, sequential, concurrent-weighted, and dynamic-requirement controllers | corrected daily Yun-lineage formulas, not canonical aliases for every model with the same abbreviation |
| Chuine logistic | `UniForc`/`UF`, `UniChill`/`UC`, `Unified`/`UN` | forcing-only, sequential chilling--forcing, and the full chilling-dependent forcing requirement | temperature-only; latent dormancy release and fitted `tc` require empirical scrutiny |
| canonical triangular | `TriangularSequential`/`SQ`, `TriangularParallel`/`PA` | triangular chilling with degree-day forcing, gated or continuously weighted | follows the `phenor`/`pyPhenology` rendering; the Chuine-lineage variant couples chilling to the requirement instead |
| integrated Dynamic Model | `PhenoFlex`/`PF` | hourly precursor conversion, flexible chill/heat overlap, and GDH forcing | temperature-only; start of chilling is supplied by the season; empirical validation remains study-specific |

This collection predicts a single terminal event. Depending on the fitted
observation, that event can be labelled flowering or full bloom, but the model
does not thereby acquire a mechanistic distinction between those stages. It
also does not yet represent dormancy induction, germination fractions,
seedling emergence, autumn senescence, snow release, water limitation, or
photoperiod.

## Formula names are not formula identities

The literature repeatedly reuses names such as thermal time, sequential,
parallel, alternating, and sigmoid. A short name is insufficient to identify
an equation. A published model identity includes at least its response
functions, controller, process start, phase boundary, threshold convention,
parameter units, and source.

Three distinctions are especially important for the present code:

- Current `SF` is a Yun-lineage daily rewrite with its documented lower clip,
  start policy, and parameterization. It must not be presented as Chuine's
  canonical UniForc model merely because both use sigmoid forcing.
- Current `BF` fixes the lower cardinal temperature at zero and follows the
  Yun normalization. It is related to, but not identical with, the general
  cardinal beta response of
  [Yin et al. (1995)](https://doi.org/10.1016/0168-1923(95)02236-Q).
- Current Yun `SM`, corrected `PM`, and `AM` must not be equated silently with
  the sequential, parallel, and alternating models of Cannell, Hänninen,
  Murray, or Kramer. The package should implement audited canonical formulas
  alongside the Yun variants when both are scientifically useful.

The same rule applies to response substitutions. In comparative-model
literature, a suffix such as `s` often denotes sigmoid rather than linear
forcing, while `b` denotes a bell-shaped rather than triangular chilling
response. These are distinct formulas, not undocumented parameter settings.
An experiment may compare interchangeable response kernels in local code, but
a named published model in the package should state the cited combination in
one self-contained source file.

### PhenoFlex and the private prototype lineage

The public twelve-parameter `PhenoFlex`/`PF` system represents a Dynamic Model
chill precursor, a growing-degree-hour forcing response, and a flexible sigmoid
transition between the processes. The parameter and state structure follows
[Luedeling et al. (2021)](https://doi.org/10.1016/j.agrformet.2021.108491).

The implementation advances the original hourly state recurrence and is tested
against an independent procedural translation of the published `chillR`
update order. A private daily prototype helped identify the lineage, but it
scales rate constants by 24 and advances the nonlinear precursor only once at a
daily mean. That operation is not mathematically equivalent to 24 hourly
updates and is not the public reference specification. No private source,
parameter fit, or data row is distributable package content.

## Remaining spring, flowering, and full-bloom families

### Canonical forcing and chilling controllers

The canonical spring-model set is used in major comparisons such as
[Basler (2016)](https://doi.org/10.1016/j.agrformet.2015.11.007) and
the [`phenor` framework](https://doi.org/10.1111/2041-210X.12970). The Chuine
trio is now present as `UF`, `UC`, and `UN`. `UN` follows the fixed
``C(t_c)`` interpretation independently shared by `phenor` and CRAN `chillR`,
and tests make the interval mapping and threshold-crossing behavior explicit.
The remaining high-value additions are:

- **Canonical sequential and parallel controllers** are implemented as `SQ` and
  `PA` following the `phenor`/`pyPhenology` rendering: triangular chilling with
  degree-day forcing and a fixed forcing requirement. A second lineage exists —
  [Chuine et al. (1999)](https://doi.org/10.1046/j.1365-3040.1999.00395.x) pairs
  the same controllers with the Sarvas sigmoid, the Hänninen triangular
  response, and a chilling-dependent requirement ``F^{*}=a\exp(bS_c)``. Those
  variants deserve distinct names rather than overwriting `SQ`/`PA`. Lineage:
  [Cannell and Smith (1983)](https://doi.org/10.2307/2403139),
  [Murray et al. (1989)](https://doi.org/10.2307/2404093),
  [Hänninen (1990)](https://doi.org/10.14214/aff.7660), and
  [Kramer (1994)](https://doi.org/10.2307/2404609).
- **Renaming `SM` and `PM`.** Both implement canonical controllers with
  Yun-lineage beta-and-logistic responses, so their names overclaim. Names such
  as `BetaSequential` and `BetaParallel` would state what they are; this is a
  breaking change and is deferred.
- The **Promoter--Inhibitor Model**, which avoids a hard boundary between
  named dormancy phases and instead evolves competing promoter and inhibitor
  states, from
  [Schaber and Badeck (2003)](https://doi.org/10.1007/s00484-003-0171-5).
- The **Chill Days** or chill/anti-chill formulation of
  [Cesaraccio et al. (2004)](https://doi.org/10.1016/j.agrformet.2004.03.002),
  a relatively simple orchard bridge between a daily chill model and later
  heat accumulation.

These families are useful not because every extra response curve improves an
ensemble, but because they encode different hypotheses about whether and how
chilling gates, overlaps with, or changes forcing.

### Photothermal and crop-flowering models

Photoperiod-sensitive models are the most direct way to expand beyond
temperature without requiring a new measured weather stream: daylength can be
derived explicitly from date and latitude.

- **PTT/PTTs** multiply or otherwise combine thermal forcing with photoperiod.
  The crop photothermal-time lineage includes
  [Masle et al. (1989)](https://doi.org/10.2135/cropsci1989.0011183X002900030036X).
- **M1/M1s** use a fitted photoperiod exponent with linear or sigmoid thermal
  forcing. In the common linear variant, a daily response has the form
  `((daylength / 10 h)^k) * max(T - Tb, 0)`. See
  [Blümel and Chmielewski (2012)](https://doi.org/10.1016/j.agrformet.2012.05.001).
- The **Wang--Engel** crop-development model composes nonlinear cardinal
  temperature, photoperiod, and vernalization responses in a daily development
  rate. See
  [Wang and Engel (1998)](https://doi.org/10.1016/S0308-521X(98)00028-6) and
  the modified formulation of
  [Streck et al. (2003)](https://doi.org/10.1016/S0168-1923(02)00228-9).
- A three-stage beta model for rice flowering demonstrates that the same crop
  can require stage-specific thermal and photoperiod responses rather than one
  threshold from planting to flowering; see
  [Yin et al. (1997)](https://doi.org/10.1016/S0378-4290(96)03456-9).

These models suggest a `VernalizationResponse` and a `PhotoperiodModifier`, but
not one universal crop-flowering base class. The controller must still specify
whether responses multiply, add, gate a transition, or change a requirement.

Broader crop and pollen models show why the driver interface should not stop at
photoperiod. A grass-pollen formulation combines temperature, cumulative
rainfall, and latitude
([García-Mozo et al. 2009](https://doi.org/10.1016/j.agrformet.2008.08.013));
a crop-model study demonstrates an explicit soil-water modifier on flowering
development
([Chauhan et al. 2019](https://doi.org/10.1038/s41598-019-43848-6)); and a
mungbean flowering model considers maximum/minimum temperature,
precipitation, daylength, solar radiation, genotype, and geographic origin
([Kozlov et al. 2020](https://doi.org/10.1186/s12870-020-02408-1)). These are
candidate domain-specific extensions, not evidence for one universal
multi-driver flowering equation.

### Orchard and grape models

Several orchard models are especially relevant to bloom prediction:

- **GFV** is a simple daily heat-sum model for grapevine flowering and
  véraison with cultivar- and event-specific thresholds. Its deliberately
  small structure makes it a good first external formula and local grape-data
  benchmark; see
  [Parker et al. (2011)](https://doi.org/10.1111/j.1755-0238.2011.00140.x)
  and the cultivar classification in
  [Parker et al. (2013)](https://doi.org/10.1016/j.agrformet.2013.06.005).
- **BRIN** combines a Bidabe chilling calculation with Richardson forcing to
  predict grapevine budburst; see
  [García de Cortázar-Atauri et al. (2009)](https://doi.org/10.1007/s00484-009-0217-4).
- **Chill Overlap** makes the transition between chill and heat accumulation
  flexible. Apple studies include
  [Darbyshire et al. (2016)](https://doi.org/10.1016/j.scienta.2015.11.032)
  and a global comparison crossing Sequential versus Chill Overlap controllers
  with alternative chill and heat submodels in
  [Darbyshire et al. (2017)](https://doi.org/10.1016/j.agrformet.2017.03.021).
  This is a useful controller-by-response experiment, but each promoted public
  model should still present its selected equation in full.
- Historical **Chilling Hours**, the **Utah Model**, the **Dynamic Model**, and
  **growing degree hours (GDH)** remain important orchard standards. The Utah
  source is
  [Richardson et al. (1974)](https://doi.org/10.21273/HORTSCI.9.4.331); the
  two-stage Dynamic recurrence is described by
  [Fishman et al. (1987a)](https://doi.org/10.1016/S0022-5193(87)80221-7)
  and
  [Fishman et al. (1987b)](https://doi.org/10.1016/S0022-5193(87)80237-0).

The last group is not daily-mean safe. Warm-hour penalties, subdaily cardinal
responses, and the Dynamic precursor recurrence make the order and duration of
hourly temperatures part of the formula execution. A review of why chill-model
units are not interchangeable is
[Luedeling and Brown (2011)](https://doi.org/10.1007/s00484-010-0352-y).

### Flowering is not automatically full bloom

Many studies obtain first-flower, full-bloom, or later-stage predictions by
fitting a separate terminal threshold for each observation. That is a valid
empirical specification, but it does not show that the intermediate stages
share the same biological controller. Phenology.jl should distinguish three
possibilities:

1. one response formula with independently fitted, ordered stage thresholds;
2. a multi-stage system that shares upstream chilling and forcing but changes
   response after budbreak or first flower; and
3. a population observation model in which first flower and full bloom are
   different quantiles of a bud- or flower-level transition distribution.

The formula identity and fit record must state which interpretation is used.
Likewise, a dormancy-release date inferred by fitting only bloom observations
is a latent, model-implied event rather than observed physiological truth.

## Dormancy induction and release

The current collection begins chilling on a fixed calendar boundary; it does
not predict entry into dormancy. A broader annual-cycle model needs to separate
growth cessation and bud set, dormancy induction, endodormancy release,
ecodormant forcing, and visible budburst or flowering. The endo-, para-, and
ecodormancy terminology originates with
[Lang et al. (1987)](https://doi.org/10.21273/HORTSCI.22.3.371), while the
interacting temperature and photoperiod control of tree phenology is reviewed
by [Singh et al. (2017)](https://doi.org/10.1111/nph.14346).

**DORMPHOT** is the clearest daily implementation target in this class. It
adds temperature--photoperiod dormancy induction and allows photoperiod to
modify forcing after chilling. Its experimental conceptual basis is
[Caffarra et al. (2011a)](https://doi.org/10.3354/cr00980), and its fitted
process model is
[Caffarra et al. (2011b)](https://doi.org/10.3354/cr00983).

Molecular and hormone models involving ABA, DAM/SVP, or gene expression are a
valuable longer-term extension, not an immediate weather-only ensemble target.
They usually require latent-state assumptions and observations unavailable in
routine phenology networks. For example, the DAM/SVP regulatory network is
reviewed by
[Falavigna et al. (2019)](https://doi.org/10.3389/fpls.2018.01990).

## Germination and emergence

Germination differs from a single-tree bloom event in one fundamental way: an
observed seed lot is a population. A useful API should predict a germination
curve, fraction, or quantile and preserve non-germinated seeds as censored
observations rather than reducing every treatment to one date.

The main missing model progression is:

- population thermal-time germination, including the temperature-response
  foundations of
  [García-Huidobro et al. (1982)](https://doi.org/10.1093/jxb/33.2.288);
- **hydrotime** and **hydrothermal time (HTT)**, which combine temperature with
  water potential and a distribution of seed thresholds, from
  [Gummerson (1986)](https://doi.org/10.1093/jxb/37.6.729),
  [Bradford (1990)](https://doi.org/10.1104/pp.94.2.840), and the cardinal
  extension of
  [Alvarado and Bradford (2002)](https://doi.org/10.1046/j.1365-3040.2002.00894.x);
- censor-aware time-to-event estimation, as developed for HTT by
  [Onofri et al. (2018)](https://doi.org/10.1016/j.eja.2018.08.011); and
- emergence models that add soil temperature and water, sowing depth,
  elongation, crust or mechanical impedance, and seed-size distributions. The
  SIMPLE model is described by
  [Dürr et al. (2001)](https://doi.org/10.2136/sssaj2001.652414x).

Seed dormancy can also cycle seasonally before germination becomes possible.
Temperature, light, and nitrate sensing are linked experimentally by
[Footitt et al. (2013)](https://doi.org/10.1111/tpj.12186). Oxygen is both a
constraint and signal during imbibition and germination; see
[Corbineau (2022)](https://doi.org/10.1017/S096025852200006X). Smoke-derived
karrikins are species-specific dormancy-release cues rather than ordinary
weather variables; see
[Nelson et al. (2011)](https://doi.org/10.4161/psb.6.9.17303). A general
physiological and ecological review is
[Finch-Savage and Leubner-Metzger (2006)](https://doi.org/10.1111/j.1469-8137.2006.01787.x).

These cues should enter as explicit treatment, soil, or seed-environment
drivers. They should not become nullable fields on every air-temperature case.

## Autumn phenology

Autumn senescence, coloration, and leaf fall are not simply spring forcing run
backwards. Candidate model families include:

- photoperiod-sensitive cooling-degree accumulation from
  [Delpierre et al. (2009)](https://doi.org/10.1016/j.agrformet.2008.11.014);
- macro-scale temperature and photoperiod models from
  [Jeong and Medvigy (2014)](https://doi.org/10.1111/geb.12206);
- coupling to the preceding spring event, demonstrated by
  [Keenan and Richardson (2015)](https://doi.org/10.1111/gcb.12890);
- productivity or carbon-sink hypotheses from
  [Zani et al. (2020)](https://doi.org/10.1126/science.abd8911); and
- drought effects from
  [Wu et al. (2022)](https://doi.org/10.1038/s41558-022-01464-9).

Autumn models deserve explicit null-model and non-occurrence checks. In a
seven-decade, 170-site Swiss comparison,
[Spafford et al. (2025)](https://doi.org/10.1016/j.agrformet.2025.110685)
found spring models comparatively robust but many autumn formulations failed
to improve consistently over a null expectation. That is a reason to retain
autumn as an important research target, not to claim that its mechanisms are
already settled.

## Driver horizon

The package should add drivers through small, declared interfaces. A model
requests only what its equation needs; unrelated case types should remain
simple.

| Driver or covariate | Representative use | Recommended representation |
|---|---|---|
| daily or subdaily air temperature | forcing, chilling, vernalization, cooling | forcing column with units and resolution contract |
| daylength and latitude | PTT/M1, DORMPHOT, dormancy induction | derive daylength from civil date and geodetic latitude, but retain method and twilight convention |
| VPD or relative humidity | moisture stress and Growing Season Index | observed/derived forcing with the humidity conversion recorded |
| soil moisture or water potential | HTT, drought gates, raingreen phenology | depth-specific soil driver; never infer one silently from precipitation |
| precipitation | rainfall-triggered green-up, emergence, autumn drought proxies | interval total with gauge/product and accumulation window recorded |
| shortwave radiation or PAR | crop photothermal development, light limitation, carbon coupling | interval mean or integral with spectral quantity explicit |
| snow cover, snow depth, or snowmelt | alpine and high-latitude release gates | state or detected event with source and detection rule |
| carbon balance or productivity | source/sink control of senescence | coupled Cropbox state or externally supplied, versioned driver |
| seed nitrate, light, oxygen, and smoke/karrikin | dormancy cycling and germination treatment | soil/treatment driver with concentration, spectrum, gas condition, or dose; not generic meteorology |
| genotype, cultivar, provenance, and population | parameter variation and photoperiod/vernalization sensitivity | immutable case metadata or hierarchical parameter effect, not a daily forcing stream |

For a compact non-temperature ecosystem example, the Growing Season Index
combines daylength, vapour-pressure deficit, and minimum temperature; see
[Jolly et al. (2005)](https://doi.org/10.1111/j.1365-2486.2005.00930.x).
Accumulated GSI variants have also used water-availability and photoperiod
information for grassland green-up; see
[Xin et al. (2015)](https://doi.org/10.1016/j.rse.2015.02.003).

Latitude and genotype require special care in transfer experiments. Latitude
is both a location/domain label and an input to deterministic daylength;
genotype may define a fixed model parameter, a hierarchical effect, or a held-
out transfer domain. Those roles must be declared rather than inferred from a
column name.

## Event graphs and model composition

A single terminal `reached` remains useful, but multi-stage systems should expose
named internal states and events. A perennial reproductive graph can begin as:

```text
growth cessation / bud set
            |
    dormancy induction
            |
  endodormancy release
            |
 ecodormant forcing / budbreak
            |
      first flower
            |
       full bloom
            |
   fruit set / véraison
```

A seed-to-crop graph has a different population boundary:

```text
after-ripening or dormancy cycling
                |
       germinated fraction
                |
        emerged fraction
                |
 vegetative stages / floral induction
                |
       anthesis / full bloom
```

An autumn extension can depend on the realized spring event and growing-season
states:

```text
leaf-out -> canopy age + productivity + water status
                              |
                       senescence onset
                              |
                    coloration -> leaf fall
```

These diagrams are dependency graphs, not a requirement that every species
passes through identical observable states. They are useful for scientific
comparison, but the current implementation should not turn every box into a
separate mixin. Each named published model should keep its response equations,
parameters, accumulation or phase logic, and event condition together in one
source file. A reader should be able to audit the complete model without
following a long composition chain.

Only genuinely generic plumbing is shared now: dated forcing access, conversion
of a year-relative start to a civil date, daily event-boundary handling, and
terminal-row extraction. Repeated response kernels can be factored later if
several independently implemented models demonstrate an identical equation,
units, and semantics. Reversible states such as frost hardiness, seed dormancy
depth, or plant water status should not be encoded as irreversible phenophase
flags.
This distinction between fixed-sequence development and fluctuating annual
states is central to the framework of
[Hänninen and Kramer (2007)](https://doi.org/10.14214/sf.313). A broader tree
review also cautions that organs may share a conceptual architecture while
retaining stage-specific rates and thresholds; see
[Delpierre et al. (2016)](https://doi.org/10.1007/s13595-015-0477-6).

## Formula and forcing records

The following fields belong in experiment manifests and paper supplements.
They are recommended research records, not an implemented package-level
provenance framework.

| Metadata | Question it answers |
|---|---|
| `formula_key`, variant, and semantic version | which exact equation and correction policy ran? |
| citation and equation source | which publication or audited lineage defines it? |
| stage and observation operator | what biological event or population quantity is predicted? |
| required drivers | which environmental and treatment variables are mandatory? |
| native resolution | at what sampling interval was the recurrence or response defined? |
| forcing contract | which statistic, interval convention, aggregation or reconstruction, timezone/calendar, and missing-data policy supplied the driver? |
| parameter units, domain, and transform | what is physically valid and what did calibration search? |
| latent states and emitted events | which intermediate dates are model-implied versus observed? |
| family and mechanism tags | which biological hypotheses does an ensemble actually contain? |

The operative reproducibility relation is:

```text
scientific prediction = formula identity x forcing contract x fitted parameters
```

Daily and hourly execution therefore need not become separate biological type
names. If the continuous equation is unchanged, a validated adapter and clock
may reuse one model system. This software reuse does not imply numerical
equivalence or parameter portability. For nonlinear responses,
`response(mean(T))` generally differs from the mean response across subdaily
temperatures. If a resolution change alters the discrete recurrence itself, it
requires a new formula variant; if only the adapter changes, the study must
still record a distinct forcing contract and resolution-specific calibration.

A future hourly-reconstruction adapter should record its source variables
(for example Tmin/Tmax), reconstruction algorithm and version, solar-time or
clock-time convention, weather product, and any bias correction. Resolution
transfer is a separate experiment from geographic or temporal transfer.

## Implementation priorities

The tiers below balance biological coverage, runtime, identifiability, source
clarity, and compatibility with the present forcing contract.

### P1: canonical daily spring and bloom models

1. Add PTT/PTTs and M1/M1s to establish the latitude/daylength adapter.
2. Audit canonical alternating, sequential, and parallel variants rather than
   renaming current Yun systems.
3. Add GFV as a compact flowering/véraison benchmark, followed by a daily
   Chill Days or BRIN bridge where source equations can be reproduced.

These additions create real controller and driver diversity while remaining
fast under daily forcing. The priority is supported by the long-term transfer
study of
[Spafford et al. (2025)](https://doi.org/10.1016/j.agrformet.2025.110685),
where intermediate-complexity spring models such as M1/PTT variants were often
competitive and no single formula won in every domain.

### P2: multi-stage and non-temperature daily models

1. Add DORMPHOT or a smaller dormancy-induction model with explicit
   photoperiod.
2. Add Chill Overlap with fixed, cited response combinations before exposing a
   general-purpose research-composition interface.
3. Add Wang--Engel or the three-stage beta crop model to exercise
   photoperiod--vernalization--stage composition.
4. Add HTT germination with seed-population fractions and censor-aware
   observations.
5. Add GSI/accumulated GSI only when the aim includes vegetation green-up or a
   compact VPD/daylength demonstration outside bloom.

### P3: subdaily orchard models and resolution experiments

1. Implement and verify Chilling Hours, Utah, Dynamic Chill Portions, and GDH
   under an hourly or validated hourly-reconstruction contract.
2. Empirically validate the implemented hourly PhenoFlex and evaluate optional
   documented variants, such as alternative forcing responses, only under
   distinct formula identities.
3. Compare daily recalibration, true hourly forcing, and reconstructed hourly
   forcing without transferring fitted parameters silently.

### P4: broad annual-cycle and coupled-process extensions

1. autumn coloration, senescence, and leaf fall, beginning with CDD and
   preceding-spring models;
2. snowmelt-gated alpine phenology, represented for example by
   [Hülber et al. (2010)](https://doi.org/10.1111/j.1365-2435.2009.01645.x),
   and reversible frost-hardiness states such as
   [Leinonen (1996)](https://doi.org/10.1006/anbo.1996.0178);
3. rainfall/soil-water green-up and drought-coupled flowering or senescence;
4. carbon/productivity-coupled autumn models;
5. oxygen, nitrate, light, smoke/karrikin, and mechanical-impedance seed
   extensions; and
6. molecular, hormonal, genotype-hierarchical, statistical, or hybrid models.

P4 does not mean scientifically unimportant. It means that these targets need
new observation types, coupled states, or domain-specific data before they can
join the initial bloom ensemble responsibly.

## Ensemble diversity and transfer experiments

An ensemble of many parameterizations is not necessarily a multi-mechanism
ensemble. Five forcing curves sharing the same start and accumulation
controller may have strongly correlated residuals. Conversely, a smaller set
spanning forcing-only, sequential chill, overlap, photoperiod, vernalization,
and water-limited families may offer more useful structural diversity.

Every member should therefore carry family tags such as:

```text
process: forcing_only | chill_then_force | overlap | dormancy_induction |
         photothermal | vernalization | hydrothermal | senescence
response: linear | sigmoid | cardinal_beta | triangular_chill |
          dynamic_chill | water_potential
stage: budbreak | first_flower | full_bloom | germination_fraction |
       emergence_fraction | senescence | leaf_fall
```

Experiments should report both member count and mechanism-family count, inspect
residual correlation or effective ensemble rank, and include leave-one-family-
out comparisons. The archived Python PM degeneracy belongs in a separate
lineage audit; it is not a public diagnostic model in the package. Multiple
calibration replicates of one formula measure fit uncertainty and do not
increase mechanism-family diversity.

The expanded pool directly supports the planned transfer questions:

- random versus early, recent, warm-winter, cold-winter, wet/dry, or
  photoperiod/latitude-stratified calibration years;
- early-to-late, site-to-site, climate-domain, cultivar, genotype, and stage
  transfer;
- leave-family-out and family-balanced ensemble transfer;
- parameter drift and non-reach coverage under warming or loss of chill;
- daily-to-hourly resolution transfer, kept separate from biological domain
  transfer; and
- shared-upstream versus independently fitted first-flower/full-bloom models.

Use the same realized target cases and optimizer budget across model families.
If a research analysis selects members or learns weights, do so only inside the
calibration design and save the rule in the experiment manifest; the package
does not perform this learning. Then evaluate the frozen rule on untouched
target domains. Report event-date error beside
event reach/non-reach coverage, because conditional RMSE can improve merely by
dropping difficult years. For germination, report calibration and validation at
the seed-lot or treatment level rather than treating every correlated seed as
an independent domain replicate.

The transfer concern is not hypothetical. Reviews and comparisons have found
similar in-domain performance among structurally different spring models and
substantial variation in spatial or climatic transferability; see
[Chuine and Régnière (2017)](https://doi.org/10.1146/annurev-ecolsys-110316-022706),
[Basler (2016)](https://doi.org/10.1016/j.agrformet.2015.11.007), and
[Asse et al. (2020)](https://doi.org/10.1016/j.agrformet.2020.107931).
Validity domains should be treated as an output of the experiment, not a
property inferred from a good pooled fit.

## Scope for the first release

The first public release does not need to implement the whole landscape. It
should establish that every included formula has:

- a cited equation and parameter/unit table;
- explicit start, gate, phase, threshold, and daily-boundary semantics;
- analytic or synthetic response and transition tests;
- a declared forcing contract and recalibration policy;
- explicit non-reach behavior; and
- a mechanism-family tag suitable for ensemble and transfer analysis.

This gives the SoftwareX contribution a durable boundary: a Cropbox-native,
formula-identified model library in which additional phenology mechanisms can
be added without reimplementing generic simulation or optimization or
conflating daily and hourly equations. Experiment and ensemble designs remain
explicit research scripts until a smaller reusable interface emerges.
