(function() {
  "use strict";
  App.PollsCustom = {
    resizeDebounceTimer: null,
    openAnswerAutosaveTimers: new WeakMap(),
    openAnswerStatusTimers: new WeakMap(),
    openAnswerSavesPending: new WeakMap(),
    openAnswerObserver: null,
    openAnswerWidths: new WeakMap(),

    initialize: function() {
      this.destroy();

      App.PollsCustom.showOpenAnswers();
      App.PollsCustom.growOpenAnswers();

      // A font that comes after the first measure breaks the text anew.
      if (document.fonts && document.fonts.ready) {
        document.fonts.ready.then(App.PollsCustom.growOpenAnswers);
      }

      $("body").on("click.pollsCustom", ".js-show-open-answers", this.handleOpenAnswersToggle.bind(this));
      $("body").on("input.pollsCustom", ".js-poll-open-answer-autosave textarea", this.handleOpenAnswerInput.bind(this));

      this.formatVisibleRatingScales();

      if ($(".js-rating-scale").length > 0) {
        $(window).on("resize.pollsCustom", this.handleWindowResize);
      }
    },

    // The open answer grows with its text and says how long it is (round 7). A hidden
    // field has no height to measure: it is measured once it is shown.
    growOpenAnswer: function(textarea) {
      if (!textarea || !textarea.closest(".dt-poll")) return;
      if (textarea.getClientRects().length === 0) return;

      textarea.style.height = "auto";
      textarea.style.height = (textarea.scrollHeight + 3) + "px";
    },

    growOpenAnswers: function() {
      document.querySelectorAll(".js-poll-open-answer-autosave textarea").forEach(function(textarea) {
        App.PollsCustom.growOpenAnswer(textarea);
        App.PollsCustom.watchOpenAnswer(textarea);
      });
    },

    // A narrower field breaks its text into more lines: whenever its width changes (window
    // made smaller, phone turned, field shown later) it is measured again. Only the width
    // counts, so the height it takes itself sets nothing off.
    watchOpenAnswer: function(textarea) {
      if (!window.ResizeObserver) return;

      if (!App.PollsCustom.openAnswerObserver) {
        App.PollsCustom.openAnswerObserver = new ResizeObserver(function(entries) {
          entries.forEach(function(entry) {
            const width = Math.round(entry.contentRect.width);
            if (App.PollsCustom.openAnswerWidths.get(entry.target) === width) return;

            App.PollsCustom.openAnswerWidths.set(entry.target, width);
            App.PollsCustom.growOpenAnswer(entry.target);
          });
        });
      }

      App.PollsCustom.openAnswerObserver.observe(textarea);
    },

    countOpenAnswer: function(form, textarea) {
      const count = form.querySelector(".js-poll-open-answer-count");
      if (!count) return;

      const length = textarea.value.length;
      const template = length === 1 ? form.dataset.countOne : form.dataset.countOther;
      count.textContent = (template || "").replace("%{count}", length);
    },

    handleOpenAnswerInput: function(event) {
      const form = event.currentTarget.closest("form");
      if (!form) return;

      this.growOpenAnswer(event.currentTarget);
      this.countOpenAnswer(form, event.currentTarget);

      clearTimeout(this.openAnswerAutosaveTimers.get(form));
      this.openAnswerAutosaveTimers.set(form, setTimeout(() => {
        this.submitOpenAnswerForm(form);
      }, 500));
    },

    submitOpenAnswerForm: function(form) {
      const textarea = form.querySelector("textarea");
      if (!textarea) return;

      const savingText = form.dataset.savingText;
      const savedText = form.dataset.savedText;
      const errorText = form.dataset.errorText;

      const status = form.querySelector(".js-poll-open-answer-status");
      if (status) {
        status.textContent = savingText || "";
        status.className = "poll-open-answer-status js-poll-open-answer-status -saving";
      }

      this.openAnswerSavesPending.set(form, (this.openAnswerSavesPending.get(form) || 0) + 1);

      $(form).off(".pollsOpenAnswer");

      $(form).on("ajax:complete.pollsOpenAnswer", (_event, _xhr, outcome) => {
        const pending = this.openAnswerSavesPending.get(form) - 1;
        this.openAnswerSavesPending.set(form, pending);

        if (!status || pending > 0) return;

        clearTimeout(this.openAnswerStatusTimers.get(form));

        if (outcome !== "success") {
          status.textContent = errorText || "";
          status.className = "poll-open-answer-status js-poll-open-answer-status -error";
          return;
        }

        // Stays: when the answer was last saved is worth knowing as long as the page is open.
        const time = new Date().toLocaleTimeString("de-DE", { hour: "2-digit", minute: "2-digit" });
        status.textContent = (savedText || "").replace("%{time}", time);
        status.className = "poll-open-answer-status js-poll-open-answer-status -saved";
      });

      $(form).submit();
    },

    // ".pollsCustom" is a jQuery event namespace — it tags bindings
    // so .off(".pollsCustom") removes only this module's handlers
    // without affecting other modules on the same elements.
    destroy: function() {
      $("body").off(".pollsCustom");
      $(window).off(".pollsCustom");
      clearTimeout(App.PollsCustom.resizeDebounceTimer);

      if (App.PollsCustom.openAnswerObserver) {
        App.PollsCustom.openAnswerObserver.disconnect();
        App.PollsCustom.openAnswerObserver = null;
        App.PollsCustom.openAnswerWidths = new WeakMap();
      }
    },

    showOpenAnswers: function() {
      $('.poll-results-open-answers').each(function() {
        const $element = $(this);
        const isOpen = sessionStorage.getItem($element.attr('id')) === 'true';

        $element.addClass(isOpen ? 'rotate-toggle-arrow' : 'hide-open-answers');
      });
    },

    formatRatingScale: function(element) {
      const $element = $(element);
      const $answersContainer = $element.find('.rating-scale-answer-container');
      const $parentContainer = $element.parent();

      $element.removeClass('vertical-rating-scale-answers');

      if ($answersContainer.width() > $parentContainer.width()) {
        $element.addClass('vertical-rating-scale-answers');
      }
    },

    formatVisibleRatingScales: function() {
      $(".js-rating-scale:visible").each(function() {
        App.PollsCustom.formatRatingScale(this);
      });
    },

    formatVisibleRatingScalesAfterRepaint: function() {
      requestAnimationFrame(function() {
        App.PollsCustom.formatVisibleRatingScales();
      });
    },

    handleOpenAnswersToggle: function(event) {
      const $wrapper = $(event.currentTarget).closest('.poll-results-open-answers');
      const $questionList = $(event.currentTarget).siblings('.poll-results-open-answers-list');
      const wrapperId = $wrapper.attr('id');
      const isOpen = sessionStorage.getItem(wrapperId) === 'true';

      sessionStorage.setItem(wrapperId, String(!isOpen));
      $wrapper.toggleClass('rotate-toggle-arrow', !isOpen);
      isOpen ? $questionList.hide('fast') : $questionList.show('fast');
    },

    handleWindowResize: function() {
      clearTimeout(App.PollsCustom.resizeDebounceTimer);

      App.PollsCustom.resizeDebounceTimer = setTimeout(function() {
        App.PollsCustom.formatVisibleRatingScales();
      }, 200);
    }
  };
}).call(this);
