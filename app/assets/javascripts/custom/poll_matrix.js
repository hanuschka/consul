(function() {
  "use strict";

  // Matrix questions on the poll page (CON-3628, round 16 in
  // galerie/abstimmungen/ENTSCHEIDUNGEN.md). Where the rows are not drawn as a table
  // (a phone, eight answers or more, a table that does not fit) they open one after the
  // other: the first row without an answer is open, a closed row shows what was chosen
  // in it, and a row that holds its answers closes and opens the next. Without this
  // script every row stays open.
  //
  // polls/questions/answers.js.erb calls answered() after it has drawn a row again.
  var ADVANCE_MS = 450;
  var RESIZE_MS = 150;

  App.PollMatrix = {
    resizeTimer: null,

    initialize: function() {
      App.PollMatrix.destroy();

      // The wizard fetches its later questions, a matrix may be among them.
      if (!document.querySelector(".js-poll-matrix, .js-question-wizard")) {
        return;
      }

      $(document).on("click.pollMatrix", ".js-matrix-toggle", App.PollMatrix.onToggle);
      $(window).on("resize.pollMatrix", App.PollMatrix.onResize);
      App.PollMatrix.layoutAll();
    },

    destroy: function() {
      $(document).off(".pollMatrix");
      $(window).off(".pollMatrix");
      clearTimeout(App.PollMatrix.resizeTimer);
    },

    matrices: function() {
      return Array.prototype.slice.call(document.querySelectorAll(".js-poll-matrix"));
    },

    rows: function(matrix) {
      return Array.prototype.slice.call(matrix.querySelectorAll(".dt-matrix--row"));
    },

    answersOf: function(row) {
      return row.querySelector("[id$='_answers']");
    },

    onResize: function() {
      clearTimeout(App.PollMatrix.resizeTimer);
      App.PollMatrix.resizeTimer = setTimeout(App.PollMatrix.layoutAll, RESIZE_MS);
    },

    layoutAll: function() {
      App.PollMatrix.matrices().forEach(App.PollMatrix.layout);
    },

    // Called by App.QuestionWizard for the question it shows: a matrix that has just been
    // fetched, or one that could not be measured while it was hidden.
    layoutIn: function(node) {
      Array.prototype.forEach.call(node.querySelectorAll(".js-poll-matrix"), App.PollMatrix.layout);
    },

    isTable: function(matrix) {
      return window.getComputedStyle(matrix).display === "grid";
    },

    // Table where it fits, otherwise the rows one after the other.
    layout: function(matrix) {
      matrix.classList.remove("-overflow");
      if (App.PollMatrix.isTable(matrix) && matrix.scrollWidth > matrix.clientWidth + 1) {
        matrix.classList.add("-overflow");
      }

      var accordion = !App.PollMatrix.isTable(matrix);
      var wasAccordion = matrix.classList.contains("-accordion");
      matrix.classList.toggle("-accordion", accordion);

      App.PollMatrix.rows(matrix).forEach(App.PollMatrix.showChosen);

      if (!accordion) {
        App.PollMatrix.rows(matrix).forEach(function(row) {
          App.PollMatrix.setOpen(row, true);
        });
      } else if (!wasAccordion) {
        var first = App.PollMatrix.firstOpenRow(matrix);
        App.PollMatrix.rows(matrix).forEach(function(row) {
          App.PollMatrix.setOpen(row, row === first);
        });
      }
    },

    setOpen: function(row, open) {
      var toggle = row.querySelector(".js-matrix-toggle");
      row.classList.toggle("-open", open);
      if (toggle) {
        toggle.setAttribute("aria-expanded", open ? "true" : "false");
      }
    },

    chosenCount: function(row) {
      var answers = App.PollMatrix.answersOf(row);
      return answers ? answers.querySelectorAll(".js-question-answered").length : 0;
    },

    // A row holds its answers: one, or as many as the row allows.
    isComplete: function(matrix, row) {
      var max = Number(matrix.dataset.max) || 1;
      return App.PollMatrix.chosenCount(row) >= max;
    },

    firstOpenRow: function(matrix) {
      var rows = App.PollMatrix.rows(matrix);
      return rows.filter(function(row) {
        return App.PollMatrix.chosenCount(row) === 0;
      })[0] || null;
    },

    // What was chosen in a row, for the line under its name while it is closed.
    showChosen: function(row) {
      var chosen = row.querySelector(".js-matrix-chosen");
      var answers = App.PollMatrix.answersOf(row);
      if (!chosen || !answers) {
        return;
      }

      var titles = Array.prototype.map.call(
        answers.querySelectorAll(".js-question-answered button, .button.answered"),
        function(button) {
          return button.textContent.trim();
        }
      ).filter(function(title, index, list) {
        return title && list.indexOf(title) === index;
      });

      chosen.textContent = titles.join(", ");
    },

    onToggle: function(event) {
      var row = event.currentTarget.closest(".dt-matrix--row");
      if (row) {
        App.PollMatrix.setOpen(row, !row.classList.contains("-open"));
      }
    },

    // Called by polls/questions/answers.js.erb once the answers of a row are drawn again.
    answered: function(boxId) {
      var box = document.getElementById(boxId);
      var row = box && box.closest(".dt-matrix--row");
      var matrix = row && row.closest(".js-poll-matrix");
      if (!row || !matrix) {
        return;
      }

      App.PollMatrix.showChosen(row);
      if (!matrix.classList.contains("-accordion") || !App.PollMatrix.isComplete(matrix, row)) {
        return;
      }

      setTimeout(function() {
        if (!row.classList.contains("-open") || !App.PollMatrix.isComplete(matrix, row)) {
          return;
        }

        var hadFocus = row.contains(document.activeElement);
        var rows = App.PollMatrix.rows(matrix);
        var next = rows.slice(rows.indexOf(row) + 1).filter(function(candidate) {
          return App.PollMatrix.chosenCount(candidate) === 0;
        })[0];

        App.PollMatrix.setOpen(row, false);
        if (!next) {
          if (hadFocus) {
            row.querySelector(".js-matrix-toggle").focus({ preventScroll: true });
          }
          return;
        }

        App.PollMatrix.setOpen(next, true);
        if (hadFocus) {
          var first = next.querySelector("[id$='_answers'] button:not(:disabled)");
          (first || next.querySelector(".js-matrix-toggle")).focus({ preventScroll: true });
        }
        if (next.getBoundingClientRect().top > window.innerHeight * 0.6) {
          var reduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
          next.scrollIntoView({ behavior: reduced ? "auto" : "smooth", block: "center" });
        }
      }, ADVANCE_MS);
    },

    // Opens the row that is, or holds, item (a mandatory row someone is sent to).
    reveal: function(item) {
      if (!item || !item.closest) {
        return;
      }

      var row = item.classList && item.classList.contains("dt-matrix--row") ? item : item.closest(".dt-matrix--row");
      if (row) {
        App.PollMatrix.setOpen(row, true);
      }
    }
  };
}).call(this);
