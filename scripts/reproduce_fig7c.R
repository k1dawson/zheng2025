# reproduce_fig7c.R: Part 1 of the project (reproduction), R half.
#
# Input:  data/songs_real.csv  (made by scripts/extract_songs.py; run that first)
# Output: the Fig 7C reproduction (plot + Mann-Whitney) and real-data values
#         to plug into the simulation (Part 2).
#
# Fill in every TODO. Each section ends with a CHECK so you know you're on track.

library(tidyverse)
library(here)
library(assertthat)
library(ggsignif)

songs <- read_csv(here("data/songs_real.csv")) |>
  mutate(full_condition = factor(full_condition,
                                 levels = c("pre", "post_early", "post_late")))

# 1. Descriptives ---------------------------------------------------------------
# TODO: count songs and get mean / SEM of `duration` for each full_condition.
desc <- songs |>
  group_by(full_condition) |>
  summarise(n = n(), mean_dur = mean(duration), sem_dur = sd(duration) / sqrt(n()))
desc

assert_that(
  desc$n[1] == 157,
  desc$n[2] == 153,
  desc$n[3] == 54
)

# CHECK: n = 157 / 153 / 54 and mean pre ~ 8.37 s, post_late ~ 4.64 s.
#        If the counts are off, stop and fix the Python step first.

# 2. Key test (the paper's analysis) --------------------------------------------
# TODO: two-sided Mann-Whitney (wilcox.test) of duration, pre vs post_late only.
#       Use exact = FALSE (there are ties/large n, and it matches scipy's default).
pre_late_test <- songs |>
  filter(full_condition %in% c("pre", "post_late")) |>
  wilcox.test(duration ~ full_condition, data = _, exact = FALSE)
pre_late_test

pre_early_test <- songs |>
  filter(full_condition %in% c("pre", "post_early")) |>
  wilcox.test(duration ~ full_condition, data = _, exact = FALSE)
pre_early_test

early_late_test <- songs |>
  filter(full_condition %in% c("post_early", "post_late")) |>
  wilcox.test(duration ~ full_condition, data = _, exact = FALSE)
early_late_test
# CHECK: p should be on the order of 1e-19 (paper: 1.53e-19).
#        Also run pre vs post_early and post_early vs post_late for completeness.

# 3. Fig 7C, side by side with the original -------------------------------------
# TODO: violin (or box + jitter) of duration by full_condition, y limits 0-16 s,
#       same colors as the paper (pre = blue, post_early = orange, post_late = green).
fig7c <- ggplot(songs, aes(x = full_condition, y = duration, fill = full_condition)) +
  geom_violin(
    trim = FALSE,
    color = NA,
    scale = "width",
    width = 0.7
  ) +
  geom_boxplot(
    width = 0.2,
    fill = "grey40",
    color = "grey40",
    median.colour = "white",
    median.linewidth = 0.8,
    outlier.shape = NA
  ) +
  annotate("rect", xmin = -Inf, xmax = Inf, ymin = 16, ymax = 30,   # NEW: hides violin above 16 s
           fill = "white") +
  geom_signif(
    comparisons = list(
      c("pre", "post_early"),
      c("pre", "post_late")
    ),
    test = "wilcox.test",
    test.args = list(exact = FALSE),
    map_signif_level = TRUE,
    y_position = c(16.8, 18),
    tip_length = 0.025,
    textsize = 5,
    size = 0.5,
    inherit.aes = FALSE,                                              # NEW
    aes(x = full_condition, y = duration, group = full_condition)     # NEW
  ) +
  scale_fill_manual(
    values = c(
      "pre" = "#4E79A7",         # Blue
      "post_early" = "#F28E2B",  # Orange
      "post_late" = "#59A14F"    # Green
    )) + 
  scale_y_continuous(
    breaks = seq(0, 16, by = 4),
    expand = expansion(mult = c(0, 0))
  ) +
  coord_cartesian(ylim = c(0, 16), clip = "off") +                  
  labs(x = NULL, y = "Song duration (s)") +
  theme_classic() +
  theme(plot.margin = margin(t = 70, r = 5, b = 5, l = 5))         
fig7c
ggsave(here("images/fig7c_reproduced.png"), fig7c, width = 4, height = 4.5, dpi = 300)

# In writeup.qmd, show images/figure7c.png (original) next to this one.

# Figure for individual mice:
songs |>
  group_by(mouse_id, full_condition) |>
  summarise(
    mean_log_dur = mean(log(duration)),
    .groups = "drop"
  ) |>
  ggplot(aes(
    x = full_condition,
    y = mean_log_dur,
    group = mouse_id
  )) +
  geom_line(alpha = 0.5) +
  geom_point(size = 2) +
  labs(
    x = "Condition",
    y = "Mean log song duration"
  ) +
  theme_classic()

#| fig-width: 6
#| fig-height: 5
#| fig-cap: "Mean log song duration per mouse (grey; point size = number of songs). Coloured points: mean across mice ± SEM (n = 5). Bracket: paired t-test on mouse means, pre vs post-late."
cond_labels <- c(pre = "Pre", post_early = "Post-early", post_late = "Post-late")
cond_colors <- c(pre = "#4E79A7", post_early = "#F28E2B", post_late = "#59A14F")

sig_stars <- function(p) {
  case_when(p < 0.001 ~ "***", p < 0.01 ~ "**", p < 0.05 ~ "*", TRUE ~ "n.s.")
}

r# Per-mouse means (and number of songs behind each mean)
mouse_cond_means <- songs |>
  group_by(mouse_id, full_condition) |>
  summarise(mean_log_dur = mean(log(duration)), n_songs = n(), .groups = "drop")

# Mean across mice ± SEM (n = 5)
group_means <- mouse_cond_means |>
  group_by(full_condition) |>
  summarise(m = mean(mean_log_dur), se = sd(mean_log_dur) / sqrt(n()))

y_top <- max(mouse_cond_means$mean_log_dur) + 0.15

ggplot(mouse_cond_means, aes(x = full_condition, y = mean_log_dur)) +
  geom_line(aes(group = mouse_id), color = "grey75", linewidth = 0.6) +
  geom_point(aes(size = n_songs), color = "grey60", alpha = 0.8) +
  geom_errorbar(data = group_means,
                aes(y = m, ymin = m - se, ymax = m + se, color = full_condition),
                width = 0.15, linewidth = 1) +
  geom_point(data = group_means, aes(y = m, color = full_condition), size = 4) +
  geom_signif(xmin = "pre", xmax = "post_late", y_position = y_top,
              annotations = paste0(sig_stars(mouse_test$p.value),
                                   "  (p = ", signif(mouse_test$p.value, 2), ")"),
              tip_length = 0.02, textsize = 4.5) +
  scale_color_manual(values = cond_colors, guide = "none") +
  scale_size_area(max_size = 6, breaks = c(1, 10, 30)) +
  scale_x_discrete(labels = cond_labels) +
  scale_y_continuous(expand = expansion(mult = c(0.05, 0.12))) +
  labs(x = NULL, y = "Mean log(song duration, s)", size = "Songs per mouse") +
  theme_classic(base_size = 14) +
  theme(axis.text = element_text(color = "black"),
        axis.title = element_text(face = "bold"),
        legend.position = "bottom")
#| fig-width: 7
#| fig-height: 5.5
#| fig-cap: "Individual songs (faint points) and per-mouse mean ± SEM, coloured by mouse. Means and SEMs are computed on log duration. UM008 has a single post-late song, so no SEM. Bracket: paired t-test on mouse means, pre vs post-late (n = 5 mice)."
cond_labels  <- c(pre = "Pre", post_early = "Post-early", post_late = "Post-late")
sec_breaks   <- c(3, 4, 6, 8, 12, 16)   # y ticks, in seconds
mouse_colors <- c("#0072B2", "#E69F00", "#009E73", "#CC79A7", "#D55E00")
sig_stars <- function(p) {
  case_when(p < 0.001 ~ "***", p < 0.01 ~ "**", p < 0.05 ~ "*", TRUE ~ "n.s.")
}

# Per-mouse mean ± SEM across that mouse's songs (log scale)
#| fig-width: 8
#| fig-height: 5.5
#| fig-cap: "Song duration by mouse. Points: individual songs; open circles and bars: mean ± SEM of log duration per mouse; n = songs per condition (pre / post-early / post-late). Bracket: paired t-test on mouse means, pre vs post-late."
cond_labels  <- c(pre = "Pre", post_early = "Post-early", post_late = "Post-late")
sec_breaks   <- c(3, 4, 6, 8, 12, 16)   # y ticks, in seconds
mouse_colors <- c("#0072B2", "#E69F00", "#009E73", "#CC79A7", "#D55E00")

sig_stars <- function(p) {
  case_when(p < 0.001 ~ "***", p < 0.01 ~ "**", p < 0.05 ~ "*", TRUE ~ "n.s.")
}

mouse_cond_means <- songs |>
  group_by(mouse_id, full_condition) |>
  summarise(mean_log_dur = mean(log(duration)),
            se = sd(log(duration)) / sqrt(n()),
            n = n(), .groups = "drop")

# Direct labels at the right end of each line: mouse ID + songs per condition
end_labels <- mouse_cond_means |>
  group_by(mouse_id) |>
  summarise(y = mean_log_dur[full_condition == "post_late"],
            label = paste0(mouse_id[1], "  (n = ", paste(n, collapse = " / "), ")")) |>
  arrange(y) |>
  mutate(y = accumulate(y, \(prev, cur) max(cur, prev + 0.09)))  # nudge apart so labels don't overlap

y_top <- max(log(songs$duration)) + 0.1

set.seed(123)
ggplot(songs, aes(x = full_condition, y = log(duration), color = mouse_id)) +
  geom_jitter(width = 0.14, height = 0, size = 1.6, alpha = 0.35, stroke = 0) +
  geom_line(data = mouse_cond_means, aes(y = mean_log_dur, group = mouse_id),
            linewidth = 1) +
  geom_errorbar(data = mouse_cond_means,
                aes(y = mean_log_dur, ymin = mean_log_dur - se, ymax = mean_log_dur + se),
                width = 0.08, linewidth = 0.9, na.rm = TRUE) +
  geom_point(data = mouse_cond_means, aes(y = mean_log_dur),
             size = 3.2, shape = 21, fill = "white", stroke = 1.4) +
  geom_text(data = end_labels, aes(x = 3.22, y = y, label = label),
            hjust = 0, size = 3.6, fontface = "bold") +
  geom_signif(xmin = "pre", xmax = "post_late", y_position = y_top,
              annotations = paste0(sig_stars(mouse_test$p.value),
                                   "  p = ", signif(mouse_test$p.value, 2),
                                   " (paired t-test, n = 5 mice)"),
              tip_length = 0.02, textsize = 4, color = "black", inherit.aes = FALSE,
              aes(x = full_condition, y = log(duration))) +
  scale_color_manual(values = mouse_colors, guide = "none") +
  scale_x_discrete(labels = cond_labels, expand = expansion(add = c(0.4, 1.3))) +
  scale_y_continuous(breaks = log(sec_breaks), labels = sec_breaks,
                     expand = expansion(mult = c(0.04, 0.08))) +
  labs(x = NULL, y = "Song duration (s, log scale)") +
  theme_classic(base_size = 14) +
  theme(axis.text = element_text(color = "black"),
        axis.title = element_text(face = "bold"),
        panel.grid.major.y = element_line(color = "grey92"))


# mouse_cond_means <- songs |>
#   group_by(mouse_id, full_condition) |>
#   summarise(mean_log_dur = mean(log(duration)),
#             se = sd(log(duration)) / sqrt(n()),
#             .groups = "drop")
# 
# y_top <- max(log(songs$duration)) + 0.1
# 
# set.seed(123)
# ggplot(songs, aes(x = full_condition, y = log(duration),
#                   color = mouse_id, group = mouse_id)) +
#   geom_point(position = position_jitter(width = 0.15, height = 0),
#              size = 1.2, alpha = 0.3) +
#   geom_line(data = mouse_cond_means, aes(y = mean_log_dur), linewidth = 0.5) +
#   geom_errorbar(data = mouse_cond_means,
#                 aes(y = mean_log_dur, ymin = mean_log_dur - se, ymax = mean_log_dur + se),
#                 width = 0.12, linewidth = 0.5, na.rm = TRUE) +
#   geom_point(data = mouse_cond_means, aes(y = mean_log_dur), size = 3) +
#   geom_signif(xmin = "pre", xmax = "post_late", y_position = y_top,
#               annotations = paste0(sig_stars(mouse_test$p.value),
#                                    "\np = ", signif(mouse_test$p.value, 2)),
#               vjust = -0.2,
#               tip_length = 0.02, textsize = 4.5, color = "black", inherit.aes = FALSE,
#               aes(x = full_condition, y = log(duration))) +
#   scale_color_manual(values = mouse_colors) +
#   scale_x_discrete(labels = cond_labels) +
#   scale_y_continuous(breaks = log(sec_breaks), labels = sec_breaks,
#                      expand = expansion(mult = c(0.05, 0.15))) +
#   labs(x = "Condition (relative to TeLC injection)",
#        y = "Song duration (s, log scale)",
#        color = "Mouse ID") +
#   theme_classic(base_size = 14) +
#   theme(axis.text = element_text(color = "black"),
#         axis.title = element_text(face = "bold"),
#         legend.position = "bottom")

# 4. Where do the songs come from? (key input to the simulation) ----------------
# TODO: count songs per mouse x full_condition. Are all 5 mice in post_late?
per_mouse <- songs |> count(mouse_id, full_condition) |>
  pivot_wider(names_from = full_condition, values_from = n, values_fill = 0)
per_mouse
# Write 2-3 sentences in the writeup about what this table implies for a pooled
# Mann-Whitney that treats every song as independent.

# 5. Per-mouse analysis on the REAL data ----------------------------------------
# Same test as analyze_songs() in dataset_simulations.R: mean log duration per
# mouse, then a paired t-test pre vs post_late (n = number of mice with both).
# TODO: compute mouse_means and run the paired test. Drop mice missing post_late
#       and SAY SO in the writeup. Note: UM008 has only 1 post-late song, so its
#       "mean" is a single value. Mention this, and consider a mixed model as a
#       robustness check: lme4::lmer(log(duration) ~ full_condition + (1 | mouse_id))

songs |> #filtering out mice that were missing post_late data (none of them, but for the sake of following the instructions)
  filter(full_condition %in% c("pre", "post_late")) |>
  distinct(mouse_id) |>
  anti_join(mouse_means, by = "mouse_id")

mouse_means <- songs |>
  filter(full_condition %in% c("pre", "post_late")) |>
  group_by(mouse_id, full_condition) |>
  summarise(mean_log_dur = mean(log(duration)), .groups = "drop") |>
  pivot_wider(names_from = full_condition, values_from = mean_log_dur) |>
  drop_na(pre, post_late)

mouse_test <- t.test(mouse_means$pre, mouse_means$post_late, paired = TRUE)
mouse_test

# 6. Generating values for the simulation (Part 2) ------------------------------
# Replace the guessed values in simulate_songs() with these:

per_mouse <- songs |>
  count(full_condition, mouse_id, name = "n_songs") |>
  group_by(full_condition) |>
  mutate(weight = n_songs / sum(n_songs)) |>
  ungroup()

sim_inputs <- list(
  n_songs        = desc$n,                                   # replaces c(157, 153, 54)
  baseline_log   = mean(log(songs$duration[songs$full_condition == "pre"])),  # replaces log(8)
  effect_late    = mean(log(songs$duration[songs$full_condition == "post_late"])) -
    mean(log(songs$duration[songs$full_condition == "pre"])),  # TODO: mean log(post_late) - mean log(pre)  (paper ratio: log(4.64/8.37))
  total_sd_log   = sd(log(
    songs$duration[songs$full_condition == "pre"]
  )),  # TODO: SD of log(duration) within pre; replaces sqrt(0.09) = 0.3
  mouse_sd       = songs |>
    filter(full_condition == "pre") |>
    group_by(mouse_id) |>
    summarise(mean_log_dur = mean(log(duration)), .groups = "drop") |>
    pull(mean_log_dur) |>
    sd(),  # TODO: SD of per-mouse mean log duration in pre
  mouse_weights  = per_mouse |>
    select(full_condition, mouse_id, weight)   # TODO: per-mouse share of songs in each condition (from per_mouse)
)
sim_inputs

saveRDS(
  sim_inputs,
  here("data/sim_inputs.rds")
)


# Then in dataset_simulations.R, center your parameter grid on these values.
