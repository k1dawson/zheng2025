# simulate_realistic.R: simulate song datasets that look like the real data,
# then analyze them the way Zheng et al. (2025) did for Fig 7C.
#
# Input:  data/songs_real.csv  (made by scripts/extract_songs.py)
# Output: data/songs_simulated_example.csv  one simulated dataset
#         data/sim_realistic_pvalues.csv    p-values from repeated simulations
#         images/fig7c_simulated.png        Fig 7C-style plot of one simulated dataset
#
# Model for one song (log scale), song k of mouse i in condition j:
#
#   log(duration) = baseline + effect_j + mouse_i + mouse_cond_ij + noise_ijk
#
#   baseline       mean log duration in pre (averaged over mice)
#   effect_j       condition effect relative to pre (0 for pre)
#   mouse_i        ~ N(0, mouse_sd)       some mice always sing longer songs
#   mouse_cond_ij  ~ N(0, mouse_cond_sd)  a mouse's level shifts in one condition
#   noise_ijk      ~ N(0, song_sd)        song-to-song variation within a session
#
# All three SDs come from one variance decomposition of the real data, so they
# are defined consistently and add up: total^2 = mouse^2 + mouse_cond^2 + song^2.

library(tidyverse)
library(here)

conditions <- c("pre", "post_early", "post_late")

# Load data in from extract_songs.py (must run first)
songs <- read_csv(here("data/songs_real.csv")) |>
  mutate(full_condition = factor(full_condition,
                                 levels = c("pre", "post_early", "post_late")))

# 1. Function: Estimate simulation parameters from the real data --------------------------
estimate_sim_params <- function(songs) {
  
  # mean, variance and count of log duration in each mouse x condition cell
  cell <- songs |>
    mutate(log_dur = log(duration),
           full_condition = factor(full_condition, levels = conditions)) |>
    group_by(mouse_id, full_condition) |>
    summarise(m = mean(log_dur), v = var(log_dur), n = n(), .groups = "drop")
  
  n_mice <- n_distinct(cell$mouse_id)
  n_cond <- n_distinct(cell$full_condition)
  stopifnot(nrow(cell) == n_mice * n_cond)  # every mouse appears in every condition
  
  # song level: pooled within-cell variance (cells with 1 song have no variance)
  song_var <- with(filter(cell, n > 1), sum(v * (n - 1)) / sum(n - 1))
  
  # cell means = grand mean + mouse part + condition part + interaction
  cell <- cell |>
    group_by(mouse_id)       |> mutate(mouse_m = mean(m)) |>
    group_by(full_condition) |> mutate(cond_m  = mean(m)) |>
    ungroup() |>
    mutate(resid = m - mouse_m - cond_m + mean(m))
  
  # sampling noise in a cell mean is song_var / n
  noise_cell <- mean(song_var / cell$n)
  
  # mouse x condition: interaction variance minus sampling noise
  interaction_var <- sum(cell$resid^2) / ((n_mice - 1) * (n_cond - 1))
  mouse_cond_var  <- max(interaction_var - noise_cell, 0)
  
  # mouse: variance of mouse averages minus what interaction + noise add to them
  mouse_avg   <- cell |> distinct(mouse_id, mouse_m) |> pull(mouse_m)
  mouse_var   <- max(var(mouse_avg) - (mouse_cond_var + noise_cell) / n_cond, 0)
  
  # condition effects: mean over mice of the cell means, relative to pre
  cond_avg <- cell |>
    distinct(full_condition, cond_m) |>
    arrange(full_condition) |>
    pull(cond_m, name = full_condition)
  
  list(
    baseline      = unname(cond_avg["pre"]),
    effects       = cond_avg - cond_avg["pre"],          # pre = 0
    mouse_sd      = sqrt(mouse_var),
    mouse_cond_sd = sqrt(mouse_cond_var),
    song_sd       = sqrt(song_var),
    counts        = cell |> select(mouse_id, full_condition, n)  # real songs per mouse x condition
  )
}

# 2. Function: Simulate one dataset --------------------------------------------------------
# effect_late: set to 0 to simulate "no treatment effect"; NULL uses the real estimate.
# resample_counts: FALSE keeps the real number of songs per mouse x condition;
#                  TRUE keeps the real totals per condition but redraws which
#                  mouse each song comes from, using the real shares.
simulate_songs_real <- function(params, effect_late = NULL, resample_counts = FALSE) {
  
  effects <- params$effects
  if (!is.null(effect_late)) effects["post_late"] <- effect_late
  
  counts <- params$counts
  if (resample_counts) {
    counts <- counts |>
      group_by(full_condition) |>
      mutate(n = as.vector(rmultinom(1, size = sum(n), prob = n / sum(n)))) |>
      ungroup()
  }
  
  mice <- unique(counts$mouse_id)
  mouse_eff <- tibble(mouse_id = mice,
                      mouse_eff = rnorm(length(mice), 0, params$mouse_sd))
  
  counts |>
    left_join(mouse_eff, by = "mouse_id") |>
    mutate(mouse_cond_eff = rnorm(n(), 0, params$mouse_cond_sd),
           effect = effects[as.character(full_condition)]) |>
    uncount(n) |>                                             # one row per song
    mutate(duration = exp(params$baseline + effect + mouse_eff + mouse_cond_eff +
                            rnorm(n(), 0, params$song_sd))) |>
    select(mouse_id, full_condition, duration)
}

# 3. Function: Analyze like the authors ---------------------------------------------------
# Two-sided Mann-Whitney on all songs pooled, pre vs post_late (as in Fig 7C).
analyze_like_authors <- function(d) {
  d2 <- filter(d, full_condition %in% c("pre", "post_late")) |> droplevels()
  test <- wilcox.test(duration ~ full_condition, data = d2, exact = FALSE)
  tibble(
    p_value       = test$p.value,
    mean_pre      = mean(d2$duration[d2$full_condition == "pre"]),
    mean_post_late = mean(d2$duration[d2$full_condition == "post_late"])
  )
}

# 4. Function: Fig 7C-style plot ----------------------------------------------------------
plot_fig7c <- function(d, title = NULL) {
  p <- analyze_like_authors(d)$p_value
  ggplot(d, aes(full_condition, duration, fill = full_condition)) +
    geom_violin(trim = FALSE, color = NA, scale = "width", width = 0.7) +
    geom_boxplot(width = 0.2, fill = "grey40", color = "grey40",
                 median.colour = "white", outlier.shape = NA) +
    annotate("segment", x = 1, xend = 3, y = 17, yend = 17) +
    annotate("text", x = 2, y = 17.8, label = sprintf("p = %.2g", p)) +
    scale_fill_manual(values = c(pre = "#4E79A7", post_early = "#F28E2B",
                                 post_late = "#59A14F"), guide = "none") +
    scale_y_continuous(breaks = seq(0, 16, 4)) +
    coord_cartesian(ylim = c(0, 18.5)) +
    labs(x = NULL, y = "Song duration (s)", title = title) +
    theme_classic()
}

# 5. Function: Per-mouse raw data plot -----------------------------------------------------
# Each dot is one song, colored by mouse and spread out side by side within each
# condition. Large points connected by lines are each mouse's mean; the number
# under each group is that mouse's song count in that condition.
# Pass several datasets as named arguments to show them side by side, e.g.
# plot_by_mouse(Real = songs, Simulated = sim1).
plot_by_mouse <- function(d, title = NULL) {
  d <- d |>
    mutate(full_condition = factor(full_condition, levels = conditions))
  
  dodge <- position_dodge(width = 0.8)
  
  mouse_summary <- d |>
    group_by(full_condition, mouse_id) |>
    summarise(mean_dur = mean(duration), n = n(), .groups = "drop")
  
  ggplot(d, aes(full_condition, duration, color = mouse_id)) +
    geom_point(position = position_jitterdodge(jitter.width = 0.12, dodge.width = 0.8),
               alpha = 0.35, size = 1) +
    geom_line(data = mouse_summary,
              aes(y = mean_dur, group = mouse_id), position = dodge, linewidth = 0.6) +
    geom_point(data = mouse_summary, aes(y = mean_dur),
               position = dodge, size = 3) +
    geom_text(data = mouse_summary, aes(y = -0.8, label = n),
              position = dodge, size = 2.8, show.legend = FALSE) +
    scale_y_continuous(breaks = seq(0, 16, 4)) +
    coord_cartesian(ylim = c(-1.2, 18)) +
    labs(x = NULL, y = "Song duration (s)", color = "Mouse", title = title,
         caption = "Small dots: songs. Large dots: mouse means. Numbers: songs per mouse.") +
    theme_classic()
}

# 6. Plot Real Song Data ---------------------------------------------------------------
# Save figures in images

ggsave(here("images/fig7c_reproduced.png"),
       plot_fig7c(songs, title = "Fig7C Real Data"), width = 4, height = 4.5, dpi = 300)

ggsave(here("images/by_mouse_real.png"),
       plot_by_mouse(songs, title = "Real Data by Mouse"), width = 9, height = 4.5, dpi = 300)

# 7. Run 1 Simulation ------------------------------------------------------------------------
# extract params from songs, generate sim1 song dataset --> analyze like authors
# plot sim data
params <- estimate_sim_params(songs)

# parameter table for the writeup
param_table <- tibble(
  parameter = c("baseline (log s)", "effect post_early", "effect post_late",
                "mouse_sd", "mouse_cond_sd", "song_sd", "total_sd (implied)"),
  value = c(params$baseline, params$effects["post_early"], params$effects["post_late"],
            params$mouse_sd, params$mouse_cond_sd, params$song_sd,
            sqrt(params$mouse_sd^2 + params$mouse_cond_sd^2 + params$song_sd^2))
)
param_table

# one example dataset, compared with the real data
set.seed(2025)
sim1 <- simulate_songs_real(params)
write_csv(sim1, here("data/songs_simulated_example.csv"))

bind_rows(real = analyze_like_authors(songs), simulated = analyze_like_authors(sim1),
          .id = "data")

sim1 |> count(full_condition)   # should be 157 / 153 / 54

ggsave(here("images/fig7c_simulated.png"),
       plot_fig7c(sim1, "Simulated data"), width = 4, height = 4.5, dpi = 300)

ggsave(here("images/by_mouse_sim.png"),
       plot_by_mouse(sim1, title = "Simulated Data by Mouse"), width = 9, height = 4.5, dpi = 300)

# repeat many times: how often does the authors' test reach p < 0.05?
n_sims <- 1000
sim_p <- bind_rows(
  observed_effect = map_dfr(1:n_sims, \(i) analyze_like_authors(simulate_songs_real(params))),
  no_effect       = map_dfr(1:n_sims, \(i) analyze_like_authors(simulate_songs_real(params, effect_late = 0))),
  .id = "scenario"
)
write_csv(sim_p, here("data/sim_realistic_pvalues.csv"))

sim_p |>
  group_by(scenario) |>
  summarise(median_p   = median(p_value),
            rate_p_005 = mean(p_value < 0.05),
            mean_pre   = mean(mean_pre),
            mean_post_late = mean(mean_post_late))
