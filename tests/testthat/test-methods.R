test_that("print stays compact on a large object", {
  set.seed(41)
  sim <- sim_pexp_msm(
    list(transition("a", "b", ~ log(1.5)), transition("b", "a", ~ log(1.5)),
         transition("b", "c", ~ log(0.05))),
    data.frame(id = 1:3000), cut = seq(0, 30, by = 0.05))
  expect_gt(nrow(sim), 20000L)

  out <- capture.output(print(sim))
  expect_lt(length(out), 20L)
  # the first line is the dimensions of the object in hand, nothing else
  expect_match(out[1L],
    paste0("^# A sim_df: ", nrow(sim), " \u00d7 ", ncol(sim), "$"))
  expect_true(any(grepl("more episodes", out)))
  # 2 header lines, then the frame's own header and `n` rows, then the footer
  short <- capture.output(print(sim, n = 2L))
  expect_length(short, 2L + 3L + 1L)
  expect_match(short[length(short)], "more episodes")
})

test_that("the printed header describes the object in hand", {
  set.seed(47)
  sim <- sim_pexp_msm(
    list(transition("healthy", "ill", ~ log(0.4) + 0.3 * x),
         transition("ill", "dead",    ~ log(0.2)),
         transition("healthy", "lost", ~ log(0.05))),
    data.frame(x = rnorm(400)), cut = seq(0, 10, by = 0.5),
    censoring_states = "lost")

  dim_line <- function(d) capture.output(print(d))[1L]
  expect_match(dim_line(sim), paste0("^# A sim_df: ", nrow(sim), " "))
  expect_match(dim_line(head(sim, 3L)), "^# A sim_df: 3 ")
  sub <- sim[sim$x > 0, ]
  expect_match(dim_line(sub), paste0("^# A sim_df: ", nrow(sub), " "))

  # no subject count anywhere in the header; that is summary()'s business
  header <- capture.output(print(head(sim, 3L)))[1:3]
  expect_false(any(grepl("subject", header)))
  expect_true(any(grepl("subjects", capture.output(print(summary(sim))))))

  # the specification is intrinsic, so it is identical before and after
  expect_equal(capture.output(print(sim))[2:3],
               capture.output(print(head(sim, 3L)))[2:3])
  # and every header line is marked as not being data
  expect_true(all(grepl("^# ", header)))
})

test_that("print falls back to a plain frame without the attribute", {
  set.seed(42)
  sim <- sim_pexp(~ log(0.3), data.frame(id = 1:10), cut = seq(0, 5, by = 0.5))
  bare <- sim[, c("id", "status"), drop = FALSE]
  expect_null(attr(bare, "simpexp"))
  expect_false(any(grepl("sim_df", capture.output(print(bare)))))
})

test_that("summary reports counts, sources and the classification", {
  set.seed(43)
  sim <- sim_pexp_msm(
    list(
      transition("healthy", "ill",  ~ log(0.4) + 0.3 * x),
      transition("ill", "dead",     ~ log(0.2) + 0.2 * t_sojourn),
      transition("healthy", "lost", ~ log(0.05) + 0.5 * x)),
    data.frame(x = rnorm(800)), cut = seq(0, 10, by = 0.5),
    censoring_states = "lost")
  s <- summary(sim)

  expect_s3_class(s, "summary.sim_df")
  expect_equal(s$subjects, 800L)
  expect_equal(s$episodes, nrow(sim))
  expect_equal(s$clock, "semi-Markov")
  # every episode is accounted for exactly once
  o <- s$outcomes
  expect_equal(o$events + o$horizon + sum(o$censoring_states) + o$add_censoring,
    nrow(sim))
  expect_equal(unname(o$censoring_states[["lost"]]),
    sum(!is.na(sim$to) & sim$to == "lost"))
  expect_equal(s$classification[["healthy->ill"]]$dependence, "covariates")
  expect_equal(s$classification[["ill->dead"]]$clock, "semi-Markov")
  expect_true(s$is_censoring[["healthy->lost"]])
  expect_false(s$is_censoring[["ill->dead"]])

  txt <- capture.output(print(s))
  expect_true(any(grepl("semi-Markov", txt)))
  expect_true(any(grepl("censored into 'lost'", txt)))
  expect_true(any(grepl("type II", txt)))
})

test_that("summary counts add_censoring separately", {
  set.seed(44)
  sim  <- sim_pexp(~ log(0.1), data.frame(id = 1:2000), cut = seq(0, 10, by = 0.5))
  cens <- add_censoring(sim, rate = 0.3)
  o    <- summary(cens)$outcomes
  expect_gt(o$add_censoring, 0L)
  expect_equal(o$events + o$horizon + o$add_censoring, nrow(cens))
  expect_true(any(grepl("add_censoring", capture.output(print(summary(cens))))))
})

test_that("summary refuses an object that lost its specification", {
  set.seed(45)
  sim <- sim_pexp(~ log(0.3), data.frame(id = 1:20), cut = seq(0, 5, by = 0.5))
  expect_error(summary(sim[, c("id", "status"), drop = FALSE]), "simpexp")
})

test_that("summary handles no censoring states and several of them", {
  set.seed(46)
  none <- sim_pexp_msm(
    list(transition("a", "b", ~ log(0.4)), transition("b", "c", ~ log(0.2))),
    data.frame(id = 1:300), cut = seq(0, 10, by = 0.5))
  o <- summary(none)$outcomes
  expect_length(o$censoring_states, 0L)
  expect_equal(o$events + o$horizon, nrow(none))
  # a zero-length vector must not produce a "censored into ''" row
  expect_false(any(grepl("censored into", capture.output(print(summary(none))))))

  two <- sim_pexp_cr(
    list(event = ~ log(0.2), withdrew = ~ log(0.1), lost = ~ log(0.1)),
    data.frame(id = 1:1000), cut = seq(0, 10, by = 0.1),
    censoring_states = c("withdrew", "lost"))
  o2 <- summary(two)$outcomes
  expect_named(o2$censoring_states, c("withdrew", "lost"))
  expect_equal(o2$events + o2$horizon + sum(o2$censoring_states), nrow(two))
  txt <- capture.output(print(summary(two)))
  expect_true(any(grepl("censored into 'withdrew'", txt)))
  expect_true(any(grepl("censored into 'lost'", txt)))
})
