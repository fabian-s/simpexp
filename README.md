
<!-- README.md is generated from README.Rmd. Please edit that file. -->

# simpexp

Simulate single-event, competing-risks and multi-state event histories
from hazards that are **piecewise constant on a time grid**.

The package is built for **time-dependency**: effects that change over
follow-up, and event histories whose hazards depend on what happened
earlier. Each transition is specified by a formula for its log-hazard,
which is evaluated on the intervals of the grid, where time is a column
of the data like any covariate. A non-proportional effect is therefore
written as an interaction of time with a covariate, in the same formula
as every other term.

Because the hazards are piecewise constant, waiting times are drawn
exactly by inverting the cumulative hazard in closed form, and the
realised transition is drawn with probabilities proportional to the
transition-specific hazards in the interval in which the event falls.
The grid is part of the model: a hazard that varies quickly needs a fine
grid.

``` r
# install.packages("pak")
pak::pak("survival-org/simpexp")
```

## Examples: from a single event to a multi-state process

Examples 1 to 4 simulate a single event with `sim_pexp()` and differ in
the formula for the log-hazard. Competing risks (`sim_pexp_cr()`) and
multi-state processes (`sim_pexp_msm()`) take one such formula per
transition. In a formula, `t` is the end of the current interval of
`cut`.

``` r
library(simpexp)

df  <- data.frame(x = rnorm(500), trt = rbinom(500, 1, 0.5))
cut <- seq(0, 10, by = 0.1)
```

### 1. Time to a single event

A baseline hazard that increases over time, with linear covariate
effects on the log-hazard.

``` r
sim <- sim_pexp(~ log(0.1) + 0.05 * t + 0.7 * trt - 0.3 * x, df, cut = cut)
head(sim, 3)
#> # A sim_df: 3 × 10
#> # states: 0, 1  |  transitions: 1  |  grid: [0, 10], 100 intervals
#>   id episode from to tstart    tstop status transition           x trt
#> 1  1       1    0  1      0 5.069200      1       0->1 -1.74356290   0
#> 2  2       1    0  1      0 1.503952      1       0->1  0.01410579   0
#> 3  3       1    0  1      0 2.160038      1       0->1 -2.21181698   0
```

### 2. Non-linear covariate effects

The formula is ordinary R code, so a non-linear effect is written as a
non-linear function.

``` r
sim_pexp(~ log(0.1) + 0.8 * sin(x) - 0.2 * x^2, df, cut = cut) |>
  (\(d) mean(d$status))()
#> [1] 0.556
```

### 3. Time-varying effects and stratification

An effect that changes over time is an interaction with `t`; a
stratified baseline is a lookup by group and interval index.

``` r
# the treatment effect declines and changes sign at t = 6
sim_pexp(~ log(0.1) + (0.9 - 0.15 * t) * trt, df, cut = cut) |> head(2)
#> # A sim_df: 2 × 10
#> # states: 0, 1  |  transitions: 1  |  grid: [0, 10], 100 intervals
#>   id episode from   to tstart     tstop status transition           x trt
#> 1  1       1    0    1      0  2.537641      1       0->1 -1.74356290   0
#> 2  2       1    0 <NA>      0 10.000000      0       <NA>  0.01410579   0

# one baseline per stratum, given as rates rather than a closed form
rates <- rbind(a = c(0.05, 0.10, 0.18, 0.10, 0.05),
               b = c(0.20, 0.15, 0.10, 0.15, 0.20))
strata <- data.frame(grp = factor(sample(c("a", "b"), 500, TRUE)))
sim_pexp(~ log(rates[cbind(grp, interval)]), strata,
         cut = c(0, 1, 2, 4, 7, 10)) |> head(2)
#> # A sim_df: 2 × 9
#> # states: 0, 1  |  transitions: 1  |  grid: [0, 10], 5 intervals
#>   id episode from   to tstart      tstop status transition grp
#> 1  1       1    0    1      0  0.7232588      1       0->1   b
#> 2  2       1    0 <NA>      0 10.0000000      0       <NA>   a
```

### 4. Time-dependent covariates

A covariate that changes over follow-up is read inside the formula, by
subject and interval. The covariate is treated as constant within each
interval of `cut`.

``` r
dose <- matrix(rnorm(500 * 100), nrow = 500)   # one value per subject and interval
sim_pexp(~ log(0.1) + 0.6 * dose[cbind(id, interval)],
         transform(df, id = seq_len(nrow(df))), cut = cut) |> head(2)
#> # A sim_df: 2 × 10
#> # states: 0, 1  |  transitions: 1  |  grid: [0, 10], 100 intervals
#>   id episode from   to tstart     tstop status transition           x trt
#> 1  1       1    0    1      0  1.459767      1       0->1 -1.74356290   0
#> 2  2       1    0 <NA>      0 10.000000      0       <NA>  0.01410579   0
```

### 5. Competing risks

One formula per cause; the names become the cause labels.

``` r
cr <- sim_pexp_cr(list(relapse = ~ log(0.1) + 0.5 * trt,
                       death   = ~ log(0.03) - 0.2 * x), df, cut = cut)
table(cr$to, useNA = "ifany")
#> 
#>       0 relapse   death    <NA> 
#>       0     339      55     106
```

### 6. Multi-state processes

A transition is the triple (origin, target, log-hazard). States may
recur, and a hazard may look back at the history of the process.

``` r
msm_sim <- sim_pexp_msm(
  list(
    transition("healthy", "ill",     ~ log(0.4) + 0.3 * x),
    transition("healthy", "dead",    ~ log(0.02)),
    transition("ill",     "healthy", ~ log(0.8) - 0.25 * t_sojourn),
    transition("ill",     "dead",    ~ log(0.05) + 0.15 * t_sojourn)
  ),
  df, cut = cut)
table(msm_sim$transition, useNA = "ifany")
#> 
#>  healthy->ill healthy->dead  ill->healthy     ill->dead          <NA> 
#>          1047            58           821            87           355
```

## One output format

All three interfaces return the same long format, one row per episode:

| id  | episode | from | to  | tstart | tstop | status | transition | …   |
|-----|---------|------|-----|--------|-------|--------|------------|-----|

`status = 0` marks a censored episode. `to` is missing if follow-up
ended or `add_censoring()` cut the episode, and names the state if the
process entered one declared as censoring.

## Markov, semi-Markov, non-Markov

The time and history variables used in the hazard formulas determine
which case applies:

| variable           | meaning                                             | process     |
|--------------------|-----------------------------------------------------|-------------|
| `t` (= `tend`)     | time since the origin                               | Markov      |
| `t_sojourn`        | time in the current state                           | semi-Markov |
| `t_entry`          | time the current state was entered                  | non-Markov  |
| `n_visits_<state>` | visits to a state so far, including the current one | non-Markov  |
| `t_total_<state>`  | time spent in a state before the current episode    | non-Markov  |
| `n_transitions`    | transitions so far                                  | non-Markov  |
| `interval`         | index of the current interval of `cut`              | Markov      |

``` r
# the hazard of dying rises with the number of illness episodes, including the current one
transition("ill", "dead", ~ log(0.02) + 0.5 * n_visits_ill)
```

`keep_history = TRUE` returns `t_entry` and the history features
(`n_visits_<state>`, `t_total_<state>`, `n_transitions`) with the
episodes. In a simulation study they can serve as oracle features.

## Censoring

Follow-up ends at the last value of `cut` (administrative censoring).
`add_censoring()` applies earlier censoring times after the simulation:

``` r
add_censoring(sim, rate = 0.1) |> (\(d) mean(d$status))()
#> [1] 0.588
add_censoring(sim, times = runif(500, 2, 10)) |> (\(d) mean(d$status))()
#> [1] 0.626
```

Censoring that depends on covariates or on the state of the process can
be simulated as part of the process, as a cause or transition that
competes with the others. For a single event this takes one extra
formula:

``` r
dep <- sim_pexp_cr(list(event = ~ log(0.15) + 0.8 * x,
                        lost  = ~ log(0.10) + 0.9 * x),
                   df, cut = cut, censoring_states = "lost")
table(to = dep$to, status = dep$status, useNA = "ifany")
#>        status
#> to        0   1
#>   0       0   0
#>   event   0 264
#>   lost  161   0
#>   <NA>   75   0
```

## Validation

The article [*Validation against other
simulators*](https://survival-org.github.io/simpexp/articles/validation.html)
compares **simpexp** with independent implementations and, where
available, closed-form results for these cases:

| case                                    | reference                                          |
|-----------------------------------------|----------------------------------------------------|
| single event, piecewise constant hazard | `msm::rpexp`                                       |
| single event, Weibull hazard            | `simsurv` (inversion of the continuous hazard)     |
| competing risks                         | closed-form probabilities, latent failure times    |
| multi-state, Markov                     | `msm::sim.msm`, with an `msm` model fitted to both |
| multi-state, semi-Markov                | `gems`                                             |

## Fitting back what was simulated

The hazards are specified under the same convention under which
piecewise exponential additive models are fitted (constant on
`(tstart, tend]`, evaluated at `tend`), so a correctly specified model
fitted to the simulated data estimates the specified coefficients. The
article [*Specifying
hazards*](https://survival-org.github.io/simpexp/articles/hazards.html)
shows how: expand the episodes into intervals and fit a Poisson model
with log exposure as offset.

## Documentation

- [Getting
  started](https://survival-org.github.io/simpexp/articles/simpexp.html)
  – the six examples above in more detail.
- [Specifying
  hazards](https://survival-org.github.io/simpexp/articles/hazards.html)
  – non-linear effects, time-varying effects, stratification and
  time-dependent covariates, each fitted back.
- [Time scales: Markov, semi-Markov,
  non-Markov](https://survival-org.github.io/simpexp/articles/time-scales.html)
  – which time and history variables a multi-state hazard may depend on.
- [Censoring](https://survival-org.github.io/simpexp/articles/censoring.html)
  – administrative, random and dependent censoring, for a single event
  and for a multi-state process.
- [Validation against other
  simulators](https://survival-org.github.io/simpexp/articles/validation.html)
- [Function
  reference](https://survival-org.github.io/simpexp/reference/)

## Relation to pammtools

The simulation functions of
[pammtools](https://github.com/adibender/pammtools) are the origin of
this package. This package is developed independently of them: it shares
no code and no dependency in either direction, so simulation and model
fitting are no longer tied to each other. pammtools keeps its own
`sim_pexp()` for now.
