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
    // Up to this width (Foundation's small screens) "Jetzt mitmachen" leads
    // to the form: the box would be too small to press in a window.
    SMALL_SCREEN: "(max-width: 39.9375em)",
    VIEWS: ["tafel", "formular"],
    // Room the window keeps to the edges of the browser.
    WINDOW_MARGIN: 24,

    initialize: function() {
      var $forms = $(".js-mitmachbox-survey-form");

      this.setupLanguageForms();
      this.setupBoardPictures();
      this.setupPictures();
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
      $form.addClass("is-wizard");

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
          $form.removeClass("is-submitting");
          return;
        }

        self.disableOffPath($form);
      });

      this.toggleOpenAnswers($form);

      this.showQuestion($form, state, this.firstIndex($form), { focus: false });
      this.setupTafel($form, state);
    },

    firstIndex: function($form) {
      var $questions = this.questions($form);

      return Math.max(this.indexOfQuestion($questions, this.reachedIds($questions)[0]), 0);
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

    // The platform's picture of the project's board lies over the plain
    // board. Where it does not load (no board yet, the platform away), the
    // plain one shows.
    setupBoardPictures: function() {
      $(".js-mitmachbox-tafel-face[data-picture]").each(function() {
        var $face = $(this);
        var probe = new Image();

        probe.onerror = function() {
          $face.removeClass("-pictured");
        };
        probe.src = $face.data("picture");
      });
    },

    // The box on the board is a picture: its welcome screen, or its thanks to
    // someone who has answered.
    setupPictures: function() {
      $(".js-mitmachbox-scene-picture").each(function() {
        var $picture = $(this);
        var draw = function() {
          var box = new window.MitmachboxBoxScreen({
            canvas: $picture.find(".js-mitmachbox-scene canvas")[0],
            fontsUrl: $picture.data("fonts-url"),
            language: String($picture.data("language")),
            uiTexts: $picture.data("ui-texts") || {}
          });

          if ($picture.data("screen") === "thanks") {
            box.thanks();
          } else {
            box.welcome();
          }

          $(document).one("turbolinks:before-cache", function() {
            box.destroy();
          });
        };

        if (window.MitmachboxBoxScreen) {
          draw();
        } else {
          $(document).one("mitmachbox:box-screen-ready", draw);
        }
      });
    },

    // The Tafel view (Tobias, 10.12.2026, galerie/mitmachbox round 2): the
    // board in the street, "Jetzt mitmachen" opens the box large in a window
    // as on app.mitmachboxen.de. The box draws the question (the admin test
    // run's BoxScreen), its keys press the answers, key 6 goes on and sends
    // the answers at the end. The questions stay in the form for keyboards
    // and screen readers and lie under the box while the window is open; the
    // form does the saving. The switch in the head of the phase changes to
    // the form, where the board stands as a picture beside the card.
    setupTafel: function($form, state) {
      var self = this;
      var $scene = $form.find(".js-mitmachbox-tafel");
      var $window = $form.find(".js-mitmachbox-window");
      var $tools = $(".js-mitmachbox-head-tools").filter(function() {
        return String($(this).data("phase")) === String($form.data("phase"));
      });

      if (!$scene.length || !$window.length) return;

      state.tafel = {
        $scene: $scene,
        $window: $window,
        $frame: $window.find(".js-mitmachbox-window-frame"),
        $body: $window.find(".js-mitmachbox-window-body"),
        $slot: $window.find(".js-mitmachbox-window-fields"),
        $fields: $form.find(".js-mitmachbox-fields"),
        $nextKey: $window.find(".js-mitmachbox-next-key"),
        $views: $tools.find(".js-mitmachbox-views"),
        $viewField: $tools.find(".js-mitmachbox-view-field"),
        open: false,
        started: false,
        finished: false
      };

      state.tafel.$views.prop("hidden", false).on("click", ".js-mitmachbox-view", function() {
        self.setView($form, state, $(this).data("view"));
      });

      // The link beside the card and the button under the picture on a phone.
      $form.on("click", ".js-mitmachbox-view", function() {
        self.setView($form, state, $(this).data("view"));
        if ($(this).data("view") === "formular") self.focusQuestion($form, state);
      });

      $form.on("click", ".js-mitmachbox-window-open", function() {
        self.openWindow($form, state);
      });

      $window.on("click", ".js-mitmachbox-key", function() {
        self.pressKey($form, state, Number($(this).data("key")));
      });

      $window.on("click", ".js-mitmachbox-restart", function() {
        self.restart($form, state);
      });

      $window.on("keydown", function(event) {
        self.onWindowKey($form, state, event);
      });

      $window.on("close", function() {
        self.closeWindow($form, state);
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
        self.fitWindow(state);
      });

      $(document).one("turbolinks:before-cache", function() {
        $(window).off(".mitmachboxTafel");
        $(document).off(".mitmachboxTafel");
        if (state.tafel.open) $window[0].close();
        if (state.tafel.box) state.tafel.box.destroy();
      });

      $scene.prop("hidden", false);
      this.setView($form, state, this.initialView($scene.data("start-view")));
    },

    // Full screen for the frame of the window (a dialog itself cannot be
    // shown full screen). Offered only where the browser can do it (not on an
    // iPhone, for one).
    setupFullscreen: function($form, state) {
      var self = this;
      var frame = state.tafel.$frame[0];
      var $button = state.tafel.$window.find(".js-mitmachbox-fullscreen");
      var label = $button.text();

      if (!$button.length || !document.fullscreenEnabled || !frame.requestFullscreen) return;

      $button.prop("hidden", false).on("click", function() {
        if (document.fullscreenElement === frame) {
          document.exitFullscreen();
        } else {
          frame.requestFullscreen();
        }
      });

      $(document).on("fullscreenchange.mitmachboxTafel", function() {
        var full = document.fullscreenElement === frame;

        state.tafel.$frame.toggleClass("is-fullscreen", full);
        $button.text(full ? $button.data("label-exit") : label);
        self.fitWindow(state);
      });
    },

    // A view chosen before a language change wins, then what the phase is
    // set to open with.
    initialView: function(startView) {
      var match = window.location.search.match(/[?&]mitmachbox_view=([^&]*)/);
      var chosen = match && decodeURIComponent(match[1]);

      if (this.VIEWS.indexOf(chosen) !== -1) return chosen;

      return this.VIEWS.indexOf(startView) !== -1 ? startView : "tafel";
    },

    setView: function($form, state, view) {
      var tafel = view === "tafel";

      state.view = view;
      $form.toggleClass("is-tafel", tafel).toggleClass("is-formular", !tafel);
      state.tafel.$viewField.val(view);
      state.tafel.$views.find(".js-mitmachbox-view").each(function() {
        $(this).attr("aria-pressed", String($(this).data("view") === view));
      });
    },

    smallScreen: function() {
      return !!(window.matchMedia && window.matchMedia(this.SMALL_SCREEN).matches);
    },

    focusQuestion: function($form, state) {
      var $prompt = this.questions($form).eq(state.current).find(".js-mitmachbox-question-prompt");

      if ($prompt.length) $prompt[0].focus({ preventScroll: true });
    },

    // The window opens on the box's welcome screen, as the box stands in the
    // street; answers already given (a draft, a closed window) go on where
    // they were. On a phone the form answers instead.
    openWindow: function($form, state) {
      var tafel = state.tafel;

      if (this.smallScreen()) {
        this.setView($form, state, "formular");
        this.scrollIntoView($form.find(".js-mitmachbox-card"));
        this.focusQuestion($form, state);
        return;
      }

      if (!tafel.$marker) tafel.$marker = $("<span hidden></span>").insertBefore(tafel.$fields);
      tafel.$fields.appendTo(tafel.$slot);

      tafel.started = $form.find(".mitmachbox-survey-option input:checked").length > 0;
      tafel.finished = false;
      tafel.open = true;
      $form.addClass("is-window").toggleClass("is-welcome", !tafel.started);

      App.DtWindow.open(tafel.$window[0]);
      this.drawTafel($form, state);
      tafel.$nextKey[0].focus();
    },

    // The questions go back into the card.
    closeWindow: function($form, state) {
      var tafel = state.tafel;

      if (!tafel.open) return;

      tafel.open = false;
      tafel.$fields.insertAfter(tafel.$marker);
      $form.removeClass("is-window is-welcome");
      if (document.fullscreenElement === tafel.$frame[0]) document.exitFullscreen();
    },

    // "Von vorn": every answer away, back to the welcome screen.
    restart: function($form, state) {
      var tafel = state.tafel;

      $form.find(".mitmachbox-survey-option input").prop("checked", false);
      $form.find(".js-mitmachbox-open-answer").val("");
      state.visited = [];
      tafel.started = false;
      tafel.finished = false;
      $form.addClass("is-welcome");

      this.toggleOpenAnswers($form);
      this.showQuestion($form, state, this.firstIndex($form), { focus: false });
      tafel.$nextKey[0].focus();
    },

    // As on app.mitmachboxen.de: 1 to 5 press the answers, 6 or Enter goes
    // on. Not while typing in a text field; Enter on another button presses
    // that button.
    onWindowKey: function($form, state, event) {
      var $target = $(event.target);

      if (event.altKey || event.ctrlKey || event.metaKey) return;
      if ($target.is("textarea, input[type=text], input:not([type])")) return;

      if (/^[1-6]$/.test(event.key)) {
        event.preventDefault();
        this.pressKey($form, state, Number(event.key));
      } else if (event.key === "Enter" && !$target.is("button:not(.js-mitmachbox-key), a, select")) {
        event.preventDefault();
        this.pressKey($form, state, 6);
      }
    },

    // Lays the window out: the box as large as the browser allows (a little
    // smaller where that shows its pixels sharp, BoxScreen.crispWidth), the
    // head, the foot and the fields under the box around it.
    fitWindow: function(state) {
      var tafel = state && state.tafel;

      if (!tafel || !tafel.open) return;

      var full = document.fullscreenElement === tafel.$frame[0];
      var margin = full ? 0 : 2 * this.WINDOW_MARGIN;
      var $body = tafel.$body;
      var chrome = tafel.$frame.children().not($body).toArray().reduce(function(sum, element) {
        return sum + $(element).outerHeight(true);
      }, 0);
      var width = window.innerWidth - margin - ($body.innerWidth() - $body.width());
      var height = window.innerHeight - margin - chrome - ($body.innerHeight() - $body.height()) -
        tafel.$slot.outerHeight(true);

      tafel.$frame[0].style.setProperty("--mitmachbox-box-width", Math.floor(this.boxWidth(width, height)) + "px");
    },

    boxWidth: function(maxWidth, maxHeight) {
      var width = Math.max(maxWidth, 280);
      var height = Math.max(maxHeight, 200);

      if (window.MitmachboxBoxScreen) return window.MitmachboxBoxScreen.crispWidth(width, height);

      return Math.min(width, height * 244 / 189);
    },

    // The box in the window, made once the module that draws it has loaded.
    box: function(state) {
      var tafel = state.tafel;

      if (!tafel.box && window.MitmachboxBoxScreen) {
        tafel.box = new window.MitmachboxBoxScreen({
          canvas: tafel.$window.find("canvas")[0],
          fontsUrl: tafel.$scene.data("fonts-url"),
          language: String(tafel.$scene.data("language")),
          uiTexts: tafel.$scene.data("ui-texts") || {}
        });
      }

      return tafel.box;
    },

    // The current question as the box draws it, in the texts the form shows
    // (the chosen language, German where a translation is missing).
    drawTafel: function($form, state) {
      var tafel = state.tafel;

      if (!tafel || !tafel.open) return;

      this.fitWindow(state);
      this.labelNextKey($form, state);

      var box = this.box(state);
      if (!box) return;

      if (!tafel.started) {
        box.welcome();
        this.updateKeys($form, state);
        return;
      }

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
    },

    // Key 6 says what it does: start, go on, or send.
    labelNextKey: function($form, state) {
      var $key = state.tafel.$nextKey;
      var label = "label-start";

      if (state.tafel.started) label = this.nextIndex($form, state.current) < 0 ? "label-submit" : "label-next";

      $key.attr("aria-label", $key.data(label));
    },

    selectOnTafel: function($form, state) {
      if (!state.tafel || !state.tafel.open || !state.tafel.box || !state.tafel.started) return;

      state.tafel.box.select(this.selection(this.optionInputs(this.questions($form).eq(state.current))));
      this.labelNextKey($form, state);
      this.updateKeys($form, state);
    },

    // Keys 1 to 5 press the answers of the question on screen, key 6 starts,
    // goes on and on the last question sends the answers. A survey that is
    // not open yet (a manager's preview) only shows the thanks.
    pressKey: function($form, state, key) {
      var tafel = state.tafel;

      if (tafel.finished) {
        if (key === 6) this.restart($form, state);
        return;
      }

      if (!tafel.started) {
        if (key !== 6) return;

        tafel.started = true;
        $form.removeClass("is-welcome");
        this.drawTafel($form, state);
        this.focusQuestion($form, state);
        return;
      }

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
        this.submitFromBox($form, state);
      }
    },

    submitFromBox: function($form, state) {
      var form = $form[0];
      var $submit = $form.find(".js-mitmachbox-submit");
      var $code = $form.find("#mitmachbox_access_code");

      if ($code.length && !$.trim($code.val())) {
        $code.trigger("focus");
        return;
      }

      if ($submit.prop("disabled")) {
        state.tafel.finished = true;
        if (state.tafel.box) state.tafel.box.thanks();
        return;
      }

      $form.addClass("is-submitting");
      if (form.requestSubmit) {
        form.requestSubmit($submit[0]);
      } else {
        $submit.trigger("click");
      }
    },

    updateKeys: function($form, state) {
      var selection = state.tafel.started ? this.selection(this.optionInputs(this.questions($form).eq(state.current))) : [];

      state.tafel.$window.find(".js-mitmachbox-key").each(function(index) {
        $(this).toggleClass("is-down", !!selection[index]);
      });
    },

    // A keyboard on the hidden answers shows its focus on the matching key.
    markFocusedKey: function($form, state) {
      if (!state.tafel || !state.tafel.open) return;

      var $inputs = this.optionInputs(this.questions($form).eq(state.current));
      var $keys = state.tafel.$window.find(".js-mitmachbox-key");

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

      // In the window the page behind stays where it is.
      if (state.tafel && state.tafel.open) {
        this.focusQuestion($form, state);
        return;
      }

      $questions.eq(index).find(".js-mitmachbox-question-prompt").trigger("focus");
      this.scrollIntoView($form.find(".js-mitmachbox-card"), { onlyIfHidden: true });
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
      if (state && state.tafel && state.tafel.open && state.tafel.box) state.tafel.box.hint(true);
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
