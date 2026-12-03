(function() {
  "use strict";

  // One question per screen, mirroring how the Mitmachbox itself asks. The
  // whole survey is in the DOM; without JavaScript it stays a plain long form
  // and the platform drops the answers that lie off the run's path.
  //
  // A random order (random_position / random_options) is dealt on the server
  // (Mitmachbox::VisitOrder, a port of the platform's visitOrder.ts) and
  // arrives as the DOM order, which everything here walks; nothing is
  // shuffled in the browser, so the path below and the server's agree.
  App.MitmachboxSurvey = {
    // Below this width (Foundation's small screens) the survey starts in the
    // form instead of on the drawn box.
    SMALL_SCREEN: "(max-width: 39.9375em)",
    VIEWS: ["tafel", "formular"],
    // Room kept above and below the box on the page, so it fits on screen.
    TAFEL_MARGIN: 64,

    initialize: function() {
      var $forms = $(".js-mitmachbox-survey-form");

      this.setupLanguageForms();
      if (!$forms.length) return;

      $forms.each(function() {
        App.MitmachboxSurvey.setup($(this));
      });
    },

    setup: function($form) {
      var self = this;
      var state = { visited: [], current: 0, survey: this.survey(this.questions($form)) };

      if (!this.questions($form).length) return;

      // The wizard gates required questions itself; native validation would
      // block the submit on a question that is not on screen.
      $form.find("input[required]").prop("required", false);
      $form.find(".js-mitmachbox-progress, .js-mitmachbox-prev, .js-mitmachbox-next")
        .prop("hidden", false);

      $form.on("click", ".js-mitmachbox-next", function() {
        self.goNext($form, state);
      });

      $form.on("click", ".js-mitmachbox-prev", function() {
        self.goPrev($form, state);
      });

      $form.on("change", "input", function() {
        self.clearError($form);
        self.toggleOpenAnswers($form);
        self.updateControls($form, state);
        self.selectOnTafel($form, state);
      });

      $form.on("submit", function(event) {
        if (!self.readyToSubmit($form, state)) {
          event.preventDefault();
          return;
        }

        self.disableOffPath($form);
      });

      this.toggleOpenAnswers($form);

      var first = this.indexOfQuestion(this.questions($form), this.reachedIds(this.questions($form))[0]);

      this.showQuestion($form, state, Math.max(first, 0), { focus: false });
      this.setupTafel($form, state);
    },

    // The language list submits itself; its button is only there without
    // JavaScript. The view travels along, so a language change keeps it.
    setupLanguageForms: function() {
      $(".js-mitmachbox-language-form").each(function() {
        var $languageForm = $(this);

        $languageForm.find(".js-mitmachbox-language-submit").prop("hidden", true);
        $languageForm.on("change", ".js-mitmachbox-language-select", function() {
          $languageForm.trigger("submit");
        });
      });
    },

    // The Tafel view: the same wizard, its question drawn on the box (the
    // admin test run's BoxScreen) and answered with the box's keys. The form
    // keeps the question for keyboards and screen readers and still does the
    // saving, so nothing is stored before the submit button is pressed.
    setupTafel: function($form, state) {
      var self = this;
      var $tafel = $form.find(".js-mitmachbox-tafel");
      var $survey = $form.closest(".mitmachbox-survey");
      var $views = $survey.find(".js-mitmachbox-views");

      if (!$tafel.length || !$views.length) return;

      state.tafel = { $el: $tafel, $views: $views, $viewField: $survey.find(".js-mitmachbox-view-field") };

      $views.prop("hidden", false).on("click", ".js-mitmachbox-view", function() {
        self.setView($form, state, $(this).data("view"));
      });

      $tafel.on("click", ".js-mitmachbox-key", function() {
        self.pressKey($form, state, Number($(this).data("key")));
      });

      $form.on("focusin focusout", "input", function() {
        self.markFocusedKey($form, state);
      });

      if (!window.MitmachboxBoxScreen) {
        $(document).one("mitmachbox:box-screen-ready", function() {
          self.drawTafel($form, state);
        });
      }

      this.setupFullscreen($form, state);

      $(window).on("resize.mitmachboxTafel", function() {
        self.fitTafel($form, state);
      });

      $(document).one("turbolinks:before-cache", function() {
        $(window).off(".mitmachboxTafel");
        $(document).off(".mitmachboxTafel");
        if (state.tafel.box) state.tafel.box.destroy();
      });

      this.setView($form, state, this.initialView());
    },

    // Full screen shows the whole form, so the keys, the text field of an
    // open answer and the buttons stay at hand. Offered only where the
    // browser can do it (not on an iPhone, for one).
    setupFullscreen: function($form, state) {
      var self = this;
      var form = $form[0];
      var $button = state.tafel.$el.find(".js-mitmachbox-fullscreen");
      var label = $button.text();

      if (!$button.length || !document.fullscreenEnabled || !form.requestFullscreen) return;

      $button.prop("hidden", false).on("click", function() {
        if (document.fullscreenElement === form) {
          document.exitFullscreen();
        } else {
          form.requestFullscreen();
        }
      });

      $(document).on("fullscreenchange.mitmachboxTafel", function() {
        var full = document.fullscreenElement === form;

        $form.toggleClass("is-fullscreen", full);
        $button.text(full ? $button.data("label-exit") : label);
        self.fitTafel($form, state);
      });
    },

    // The box as large as there is room for: the column's width, the
    // screen's height less the rest of the form in full screen; a little
    // smaller where that shows the box's pixels sharp (BoxScreen.crispWidth).
    fitTafel: function($form, state) {
      if (!this.tafelShown(state) || !window.MitmachboxBoxScreen) return;

      var $tafel = state.tafel.$el;
      var $box = $tafel.find(".adm-mitmachbox-box");
      var full = document.fullscreenElement === $form[0];
      var maxHeight = window.innerHeight - this.TAFEL_MARGIN;

      if (full) {
        maxHeight = window.innerHeight - ($form.innerHeight() - $form.height()) -
          ($tafel.outerHeight(true) - $box.outerHeight(true));
        $form.children(":visible").not($tafel).each(function() {
          maxHeight -= $(this).outerHeight(true);
        });
      }

      var width = window.MitmachboxBoxScreen.crispWidth($form.width(), Math.max(maxHeight, 0));

      $form[0].style.setProperty("--mitmachbox-box-width", width + "px");
    },

    // A view chosen before a language change wins, else the screen decides.
    initialView: function() {
      var match = window.location.search.match(/[?&]mitmachbox_view=([^&]*)/);
      var chosen = match && decodeURIComponent(match[1]);

      if (this.VIEWS.indexOf(chosen) !== -1) return chosen;

      return window.matchMedia && window.matchMedia(this.SMALL_SCREEN).matches ? "formular" : "tafel";
    },

    setView: function($form, state, view) {
      var tafel = view === "tafel";

      state.view = view;
      $form.toggleClass("is-tafel", tafel);
      state.tafel.$el.prop("hidden", !tafel);
      state.tafel.$viewField.val(view);
      state.tafel.$views.find(".js-mitmachbox-view").each(function() {
        $(this).attr("aria-pressed", String($(this).data("view") === view));
      });

      this.drawTafel($form, state);
    },

    tafelShown: function(state) {
      return !!state.tafel && state.view === "tafel";
    },

    // The box, made once the module that draws it has loaded.
    box: function(state) {
      var tafel = state.tafel;

      if (!tafel.box && window.MitmachboxBoxScreen) {
        tafel.box = new window.MitmachboxBoxScreen({
          canvas: tafel.$el.find("canvas")[0],
          fontsUrl: tafel.$el.data("fonts-url"),
          language: String(tafel.$el.data("language")),
          uiTexts: tafel.$el.data("ui-texts") || {}
        });
      }

      return tafel.box;
    },

    // The current question as the box draws it, in the texts the form shows
    // (the chosen language, German where a translation is missing).
    drawTafel: function($form, state) {
      if (!this.tafelShown(state)) return;

      var box = this.box(state);
      if (!box) return;

      var $question = this.questions($form).eq(state.current);
      var $inputs = this.optionInputs($question);

      box.question({
        question: {
          prompt: $.trim($question.find(".js-mitmachbox-question-prompt").text()),
          multiple: $inputs.is("[type=checkbox]"),
          options: $inputs.map(function() {
            return { label: $.trim($form.find("label[for='" + this.id + "']").text()) };
          }).get()
        },
        step: state.progress.step,
        total: state.progress.total,
        selection: this.selection($inputs)
      });
      this.updateKeys($form, state);
      this.fitTafel($form, state);
    },

    selectOnTafel: function($form, state) {
      if (!this.tafelShown(state) || !state.tafel.box) return;

      state.tafel.box.select(this.selection(this.optionInputs(this.questions($form).eq(state.current))));
      this.updateKeys($form, state);
    },

    // Keys 1 to 5 press the answers of the question on screen, key 6 goes on.
    // On the last question it leads to the submit button instead of saving:
    // the answers are only stored by pressing that button.
    pressKey: function($form, state, key) {
      if (key <= 5) {
        var input = this.optionInputs(this.questions($form).eq(state.current))[key - 1];

        if (input && !input.disabled) input.click();
        return;
      }

      if (this.nextIndex($form, state.current) >= 0) {
        this.goNext($form, state);
      } else if (!this.answered($form, state.current)) {
        this.showError($form, state);
      } else {
        var $submit = $form.find(".js-mitmachbox-submit");

        $submit.trigger("focus");
        this.scrollIntoView($submit);
      }
    },

    updateKeys: function($form, state) {
      var selection = this.selection(this.optionInputs(this.questions($form).eq(state.current)));

      state.tafel.$el.find(".js-mitmachbox-key").each(function(index) {
        $(this).toggleClass("is-down", !!selection[index]);
      });
    },

    // A keyboard on the hidden answers shows its focus on the matching key.
    markFocusedKey: function($form, state) {
      if (!this.tafelShown(state)) return;

      var $inputs = this.optionInputs(this.questions($form).eq(state.current));
      var $keys = state.tafel.$el.find(".js-mitmachbox-key");

      $inputs.each(function(index) {
        var focused = this === document.activeElement && this.matches(":focus-visible");

        $keys.eq(index).toggleClass("is-focused", focused);
      });
    },

    optionInputs: function($question) {
      return $question.find(".mitmachbox-survey-option input");
    },

    selection: function($inputs) {
      return $inputs.map(function() {
        return this.checked;
      }).get();
    },

    // The text field of an open-answer option is shown and sent only while
    // that option is chosen. Without JavaScript it stays open; the server
    // drops a text whose option was not chosen.
    toggleOpenAnswers: function($form) {
      $form.find(".js-mitmachbox-open-answer").each(function() {
        var $text = $(this);
        var chosen = $("#" + $text.data("input-id")).is(":checked");

        $text.prop("disabled", !chosen);
        $text.closest(".js-mitmachbox-open-answer-field").prop("hidden", !chosen);
      });
    },

    questions: function($form) {
      return $form.find(".js-mitmachbox-question");
    },

    showQuestion: function($form, state, index, options) {
      var $questions = this.questions($form);

      state.current = index;
      $questions.prop("hidden", true);
      $questions.eq(index).prop("hidden", false);

      this.clearError($form);
      this.updateControls($form, state);
      this.drawTafel($form, state);

      if (options && options.focus === false) return;

      var $prompt = $questions.eq(index).find(".js-mitmachbox-question-prompt");
      $prompt.trigger("focus");
      if (this.tafelShown(state)) {
        this.scrollIntoView(state.tafel.$el, { onlyIfHidden: true });
      } else {
        this.scrollIntoView($questions.eq(index));
      }
    },

    goNext: function($form, state) {
      if (!this.answered($form, state.current)) {
        this.showError($form, state);
        return;
      }

      var target = this.nextIndex($form, state.current);
      if (target < 0) return;

      state.visited.push(state.current);
      this.showQuestion($form, state, target);
    },

    goPrev: function($form, state) {
      if (!state.visited.length) return;

      this.showQuestion($form, state, state.visited.pop());
    },

    // The last question of the run gets the submit button instead of "next" —
    // an option that ends the survey makes its own question the last one.
    updateControls: function($form, state) {
      var last = this.nextIndex($form, state.current) < 0;

      $form.find(".js-mitmachbox-prev").prop("hidden", !state.visited.length);
      $form.find(".js-mitmachbox-next").prop("hidden", last);
      $form.find(".js-mitmachbox-submit").prop("hidden", !last);
      $form.find(".js-mitmachbox-access-code").prop("hidden", !last);

      this.updateProgress($form, state);
    },

    // As on the box, the total is only shown when every path still possible
    // from here has the same length, so it never has to be corrected. The bar
    // measures against the longest path and so never moves backwards.
    updateProgress: function($form, state) {
      var step = state.visited.length + 1;
      var answered = this.visitedOptionIds($form, state);
      var range = this.pathRange(state.survey, state.current, answered, { left: 20000 });
      var $label = $form.find(".js-mitmachbox-progress-label");
      var $bar = $form.find(".js-mitmachbox-progress-bar");

      state.progress = { step: step, total: 0 };

      if (range && range.min === range.max) {
        var total = step - 1 + range.max;

        state.progress.total = total;
        $label.text($label.data("template").replace("{current}", step).replace("{total}", total));
      } else {
        $label.text($label.data("template-open").replace("{current}", step));
      }

      $bar.closest(".progress").prop("hidden", !range);
      if (range) $bar.css("width", (100 * step / (step - 1 + range.max)) + "%");
    },

    survey: function($questions) {
      var survey = { questions: [], indexById: {}, conditionOptionIds: [] };

      $questions.each(function(index) {
        var $question = $(this);
        var question = {
          id: $question.data("question-id"),
          required: !!$question.data("required"),
          conditionOptionIds: $question.data("condition-option-ids") || [],
          options: $question.find("input[type=radio]").map(function() {
            return {
              id: Number($(this).val()),
              nextQuestionId: $(this).data("next-question-id"),
              endsSurvey: !!$(this).data("ends-survey")
            };
          }).get()
        };

        survey.questions.push(question);
        survey.indexById[question.id] = index;
        survey.conditionOptionIds = survey.conditionOptionIds.concat(question.conditionOptionIds);
      });

      return survey;
    },

    // Answers of the questions already passed; the current one is still open.
    visitedOptionIds: function($form, state) {
      var $questions = this.questions($form);

      return $.map(state.visited, function(index) {
        return $questions.eq(index).find("input:checked").map(function() {
          return Number($(this).val());
        }).get();
      });
    },

    // Shortest and longest number of questions from index on, over every
    // answer still possible (Mitmachbox::SurveyPath#path_range). Only
    // single-choice answers branch, and only those a condition refers to are
    // carried along. Null once the budget is used up.
    pathRange: function(survey, index, optionIds, budget) {
      if (index >= survey.questions.length) return { min: 0, max: 0 };
      if (budget.left === 0) return null;

      budget.left--;

      var self = this;
      var question = survey.questions[index];
      var min = Infinity;
      var max = 0;
      var seen = [];

      var visit = function(target, optionId) {
        var key = target + ":" + optionId;
        if (seen.indexOf(key) !== -1) return true;

        seen.push(key);

        var followed = optionId ? optionIds.concat([optionId]) : optionIds;
        var range = self.pathRange(survey, self.skipHidden(survey, target, followed), followed, budget);
        if (!range) return false;

        min = Math.min(min, range.min);
        max = Math.max(max, range.max);
        return true;
      };

      if (question.options.length) {
        for (var i = 0; i < question.options.length; i++) {
          var option = question.options[i];
          var carried = survey.conditionOptionIds.indexOf(option.id) !== -1 ? option.id : null;

          if (!visit(this.branchTarget(survey, index, option), carried)) return null;
        }
        if (!question.required && !visit(index + 1, null)) return null;
      } else if (!visit(index + 1, null)) {
        return null;
      }

      return { min: 1 + min, max: 1 + max };
    },

    branchTarget: function(survey, index, option) {
      if (option.endsSurvey) return survey.questions.length;
      if (!option.nextQuestionId) return index + 1;

      var target = survey.indexById[option.nextQuestionId];
      return target > index ? target : survey.questions.length;
    },

    skipHidden: function(survey, index, optionIds) {
      var target = index;

      while (target < survey.questions.length && !this.conditionMetBy(survey.questions[target], optionIds)) {
        target++;
      }

      return target;
    },

    conditionMetBy: function(question, optionIds) {
      if (!question.conditionOptionIds.length) return true;

      return question.conditionOptionIds.some(function(optionId) {
        return optionIds.indexOf(optionId) !== -1;
      });
    },

    answered: function($form, index) {
      var $question = this.questions($form).eq(index);
      if (!$question.data("required")) return true;

      return $question.find("input:checked").length > 0;
    },

    // Nothing may be submitted while a required question on the path is still
    // unanswered — reachable by pressing Enter rather than the button.
    readyToSubmit: function($form, state) {
      var $questions = this.questions($form);
      var reached = this.reachedIds($questions);
      var missing = -1;

      $questions.each(function(index) {
        if (missing >= 0) return;
        if (reached.indexOf($(this).data("question-id")) === -1) return;
        if (!App.MitmachboxSurvey.answered($form, index)) missing = index;
      });

      if (missing < 0) return true;

      this.showQuestion($form, state, missing);
      this.showError($form, state);
      return false;
    },

    disableOffPath: function($form) {
      var $questions = this.questions($form);
      var reached = this.reachedIds($questions);

      $questions.each(function() {
        var $question = $(this);
        var onPath = reached.indexOf($question.data("question-id")) !== -1;

        $question.find("input").prop("disabled", !onPath);
        if (!onPath) $question.find(".js-mitmachbox-open-answer").prop("disabled", true);
      });
    },

    // Where the current answer leads: the index of the follow-up question, or
    // -1 when the run ends here.
    nextIndex: function($form, index) {
      var $questions = this.questions($form);
      var next = -1;

      $.each(this.reachedIds($questions), function(_, questionId) {
        var candidate = App.MitmachboxSurvey.indexOfQuestion($questions, questionId);

        if (next < 0 && candidate > index) next = candidate;
      });

      return next;
    },

    reachedIds: function($questions) {
      var reached = [];
      var index = 0;

      while (index < $questions.length) {
        var $question = $questions.eq(index);

        if (!this.conditionMet($questions, $question, reached)) {
          index++;
          continue;
        }

        reached.push($question.data("question-id"));

        var $chosen = $question.find("input[type=radio]:checked");
        if ($chosen.length !== 1) {
          index++;
          continue;
        }
        if ($chosen.data("ends-survey")) break;

        var next = $chosen.data("next-question-id");
        if (!next) {
          index++;
          continue;
        }

        var target = this.indexOfQuestion($questions, next);
        if (target <= index) break;

        index = target;
      }

      return reached;
    },

    conditionMet: function($questions, $question, reached) {
      var optionIds = $question.data("condition-option-ids");
      if (!optionIds || !optionIds.length) return true;

      var sourceId = $question.data("condition-question-id");
      if (reached.indexOf(sourceId) === -1) return false;

      var chosen = $questions.eq(this.indexOfQuestion($questions, sourceId)).find("input:checked").map(function() {
        return Number($(this).val());
      }).get();

      return chosen.some(function(optionId) {
        return optionIds.indexOf(optionId) !== -1;
      });
    },

    indexOfQuestion: function($questions, questionId) {
      var found = -1;

      $questions.each(function(index) {
        if ($(this).data("question-id") === questionId) found = index;
      });

      return found;
    },

    showError: function($form, state) {
      var $error = $form.find(".js-mitmachbox-error");

      $error.text($error.data("message")).prop("hidden", false);
      if (state && this.tafelShown(state) && state.tafel.box) state.tafel.box.hint(true);
    },

    clearError: function($form) {
      $form.find(".js-mitmachbox-error").prop("hidden", true).text("");
    },

    // onlyIfHidden: leave the page where it is while the element's top is
    // in the upper half of the window.
    scrollIntoView: function($element, options) {
      var top = $element.offset().top - 100;
      var scrolled = $(window).scrollTop();

      if (options && options.onlyIfHidden && top >= scrolled && top < scrolled + $(window).height() / 2) return;

      $("html, body").animate({ scrollTop: top }, 300);
    }
  };
}).call(this);
