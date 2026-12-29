(function() {
  "use strict";

  App.ProposalProgressChartComponent = {
    PROGRESS_COLOR: "#004a83",
    SUCCESS_COLOR: "#ff7f0e",
    ACHIEVEMENT_COLOR: "#ff0000",
    GOAL_COLOR: "#005c92",
    FONT_SIZE: 14,
    Y_AXIS_HEADROOM: 1.1,

    initialize() {
      App.ChartInstances.destroyDetached();
      document.querySelectorAll(".js-proposal-progress-chart").forEach(this.initChart.bind(this));
    },

    initChart(container) {
      if (container.dataset.chartInitialized === "true") return;

      container.dataset.chartInitialized = "true";

      $.when(
        App.Ajax.get(container.dataset.proposalResourcesUrl),
        App.Ajax.get(container.dataset.proposalGraphUrl),
        App.Ajax.get(container.dataset.successfulProposalGraphUrl),
        App.Ajax.get(container.dataset.proposalAchievementsUrl)
      )
        .done(this.drawFromResponses.bind(this, container))
        .fail(this.showLoadError.bind(this, container));
    },

    showLoadError(container) {
      container.classList.add("-load-failed");
    },

    drawFromResponses(container, resources, progress, success, achievements) {
      if (!container.isConnected) return;

      this.draw(container, {
        goals: resources[0],
        progress: progress[0],
        success: success[0],
        achievements: achievements[0]
      });
    },

    // The colours of the lines: the ones the page names (--dt-chart-progress,
    // --dt-chart-success, --dt-chart-goal on the card of the chart), else the fixed ones.
    colors(container) {
      const style = window.getComputedStyle(container);
      const named = (name) => style.getPropertyValue(name).trim();

      return {
        progress: named("--dt-chart-progress") || this.PROGRESS_COLOR,
        success: named("--dt-chart-success") || this.SUCCESS_COLOR,
        goal: named("--dt-chart-goal") || this.GOAL_COLOR,
        themed: named("--dt-chart-progress") !== ""
      };
    },

    draw(container, series) {
      const keys = this.sortedKeys(series);
      const colors = this.colors(container);
      const goals = series.goals.map((goal) => ({ value: goal.required_supports, text: goal.title }));
      const chartConfig = {
        type: "line",
        data: {
          labels: keys.map((key) => this.formatLabel(container, key)),
          datasets: [
            this.progressDataset(container, keys, series, colors),
            this.successDataset(container, keys, series, colors)
          ]
        },
        options: this.chartOptions(container, keys, series, goals),
        plugins: [this.goalLinesPlugin(goals, colors)]
      };

      App.ChartLoadingPlaceholder.markWhenRendered(chartConfig, container);

      new Chart(container.querySelector("canvas"), chartConfig);
    },

    sortedKeys(series) {
      const keys = new Set([
        ...Object.keys(series.progress),
        ...Object.keys(series.success),
        ...Object.keys(series.achievements)
      ]);

      return Array.from(keys).sort((first, second) => this.chronologicalRank(first) - this.chronologicalRank(second));
    },

    chronologicalRank(key) {
      const day = key.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
      const week = key.match(/^(\d{1,2})\/(\d{4})$/);
      const month = key.match(/^(\d{4})-(\d{1,2})$/);

      if (day) return Number(day[1]) * 10000 + Number(day[2]) * 100 + Number(day[3]);
      if (week) return Number(week[2]) * 100 + Number(week[1]);
      if (month) return Number(month[1]) * 100 + Number(month[2]);

      return 0;
    },

    progressDataset(container, keys, series, colors) {
      const pointColors = keys.map((key) => {
        return this.hasKey(series.achievements, key) ? this.ACHIEVEMENT_COLOR : colors.progress;
      });

      return {
        label: container.dataset.proposalGraphProgressLabel,
        data: this.valuesFor(keys, series.progress),
        borderColor: colors.progress,
        backgroundColor: colors.progress,
        pointBackgroundColor: pointColors,
        pointBorderColor: pointColors,
        pointRadius: keys.map((key) => (this.hasKey(series.achievements, key) ? 5 : 2.5)),
        borderWidth: 2,
        tension: 0,
        spanGaps: true
      };
    },

    successDataset(container, keys, series, colors) {
      return {
        label: container.dataset.proposalGraphSuccessLabel,
        data: this.valuesFor(keys, series.success),
        borderColor: colors.success,
        backgroundColor: colors.success,
        // Where the page names the colours the ideal line is dashed: not the colour alone tells the two apart.
        borderDash: colors.themed ? [6, 4] : [],
        pointRadius: colors.themed ? 0 : 2.5,
        borderWidth: 2,
        tension: 0,
        spanGaps: true
      };
    },

    chartOptions(container, keys, series, goals) {
      return {
        responsive: true,
        maintainAspectRatio: false,
        interaction: {
          mode: "index",
          intersect: false
        },
        plugins: {
          legend: {
            position: "bottom",
            labels: {
              font: { size: this.FONT_SIZE }
            }
          },
          tooltip: {
            titleFont: { size: this.FONT_SIZE },
            bodyFont: { size: this.FONT_SIZE },
            callbacks: {
              title: (items) => this.tooltipTitle(container, keys, series.achievements, items[0].dataIndex)
            }
          }
        },
        scales: {
          x: {
            ticks: {
              autoSkip: true,
              maxTicksLimit: 13,
              maxRotation: 0,
              font: { size: this.FONT_SIZE }
            }
          },
          y: {
            beginAtZero: true,
            suggestedMax: this.yAxisMax(container, series, goals),
            ticks: {
              font: { size: this.FONT_SIZE }
            },
            title: {
              display: true,
              text: container.dataset.proposalGraphSupportsLabel,
              font: { size: this.FONT_SIZE }
            }
          }
        }
      };
    },

    yAxisMax(container, series, goals) {
      const highestValue = Math.max(
        0,
        ...Object.values(series.progress),
        ...Object.values(series.success),
        ...goals.map((goal) => goal.value)
      );

      if (highestValue === 0) return parseInt(container.dataset.proposalSuccess, 10);

      return Math.round(highestValue * this.Y_AXIS_HEADROOM);
    },

    tooltipTitle(container, keys, achievements, index) {
      const key = keys[index];
      const label = this.formatLabel(container, key);

      if (this.hasKey(achievements, key)) return label + ": " + achievements[key].title;

      return label;
    },

    goalLinesPlugin(goals, colors) {
      return {
        id: "proposalGoalLines",
        afterDatasetsDraw: (chart) => this.drawGoalLines(chart, goals, colors)
      };
    },

    drawGoalLines(chart, goals, colors) {
      const context = chart.ctx;
      const area = chart.chartArea;

      context.save();
      context.strokeStyle = colors.goal;
      context.fillStyle = colors.goal;
      context.font = this.FONT_SIZE + "px " + Chart.defaults.font.family;
      context.textAlign = "right";
      context.lineWidth = 1;

      goals.forEach((goal) => {
        const y = chart.scales.y.getPixelForValue(goal.value);

        if (y < area.top || y > area.bottom) return;

        context.beginPath();
        context.moveTo(area.left, y);
        context.lineTo(area.right, y);
        context.stroke();
        context.fillText(goal.text, area.right - 4, y - 4);
      });

      context.restore();
    },

    valuesFor(keys, values) {
      return keys.map((key) => (this.hasKey(values, key) ? values[key] : null));
    },

    formatLabel(container, key) {
      const dayParts = key.match(/^\d{4}-(\d{1,2})-(\d{1,2})$/);

      if (container.dataset.proposalGraphGroupBy || !dayParts) return key;

      return dayParts[1] + "/" + dayParts[2];
    },

    hasKey(object, key) {
      return Object.prototype.hasOwnProperty.call(object, key);
    }
  };
}).call(this);
