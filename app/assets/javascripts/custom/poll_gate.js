(function() {
  "use strict";

  // Who cannot answer a poll yet (variant B, decided 04.12., see
  // galerie/abstimmungen/ENTSCHEIDUNGEN.md): the line in the head of the poll says what is
  // in the way; its step, and a tap on any answer, opens the window of
  // Polls::GateComponent, for a visitor who is not signed in the sign-in window
  // (auth_window.js, the address in data-gate-sign-in of the questions). A citizen whose
  // account lacks the postcode or the date of birth fills them in there: the form is sent
  // in the background, and the page is drawn again where it stood, now with answers that
  // respond. Without scripts the steps of the line are plain links and the form a plain
  // form.
  App.PollGate = {
    pressedOn: null,
    place: "pollGatePlace",

    initialize: function() {
      var gate = App.PollGate;
      gate.destroy();
      gate.returnToPlace();

      // The form also stands in the sign-in window of any note (account/missing_data), on
      // pages without a poll.
      $(document).on("submit.pollGate", ".js-poll-gate-form", gate.onSave);
      $(document).on("input.pollGate", ".js-poll-gate-date", gate.onDate);
      $(document).on("click.pollGate", ".dt-poll-questions.-gate", gate.onAnswer);
      $(document).on("submit.pollGate", ".dt-poll-questions.-gate form", gate.onOpen);

      if (!gate.dialog()) {
        return;
      }

      $(document).on("click.pollGate", ".js-poll-gate-open", gate.onOpen);
      $(document).on("click.pollGate", ".js-poll-gate-close", gate.close);
      $(document).on("mousedown.pollGate", ".js-poll-gate", function(event) {
        gate.pressedOn = event.target;
      });
      $(document).on("click.pollGate", ".js-poll-gate", gate.onBackdrop);
    },

    destroy: function() {
      var dialog = App.PollGate.dialog();

      $(document).off(".pollGate");
      if (dialog && dialog.open) {
        dialog.close();
      }
    },

    dialog: function() {
      var dialog = document.querySelector(".js-poll-gate");

      return dialog && dialog.showModal ? dialog : null;
    },

    onOpen: function(event) {
      var dialog = App.PollGate.dialog();
      var questions = event.target.closest && event.target.closest(".dt-poll-questions[data-gate-sign-in]");

      if (questions && App.AuthWindow) {
        event.preventDefault();
        App.AuthWindow.open(questions.getAttribute("data-gate-sign-in"));
        return;
      }
      if (!dialog) {
        return;
      }

      event.preventDefault();
      if (!dialog.open) {
        dialog.showModal();
      }
    },

    // A tap on an answer of a poll that does not respond. What still works on such a page
    // (the large view of an answer, a link to more) keeps working.
    onAnswer: function(event) {
      var target = event.target;

      if (!target.closest || !target.closest(".poll-question-list")) {
        return;
      }
      if (target.closest("a[href], [data-answer-view], .dt-answer-more")) {
        return;
      }

      App.PollGate.onOpen(event);
    },

    close: function() {
      var dialog = App.PollGate.dialog();

      if (dialog && dialog.open) {
        dialog.close();
      }
    },

    // A click beside the window closes it; one that began inside (a marked text) does not.
    onBackdrop: function(event) {
      if (event.target === this && App.PollGate.pressedOn === this) {
        this.close();
      }
    },

    // A date of birth typed as digits gets its dots: 27031985 becomes 27.03.1985, which is
    // what a number pad without a dot needs. What is typed with its own separators
    // (27.3.1985) stays as it is; the server reads both.
    onDate: function(event) {
      var type = event.originalEvent && event.originalEvent.inputType;
      var value = this.value.replace(/\.{2,}/g, ".");
      var digits = value.replace(/\D/g, "");

      if (type && type.indexOf("delete") === 0) {
        return;
      }
      if (/^(\d{0,2}|\d{2}\.\d{0,2}|\d{2}\.\d{2}\.\d{0,4}|\d{0,8})$/.test(value)) {
        value = digits.slice(0, 2) + (digits.length >= 2 ? "." : "") + digits.slice(2, 4) +
                (digits.length >= 4 ? "." : "") + digits.slice(4, 8);
      }
      if (value !== this.value) {
        this.value = value;
      }
    },

    onSave: function(event) {
      var form = this;
      var button = form.querySelector(".js-poll-gate-save");

      event.preventDefault();
      if (form.getAttribute("aria-busy") === "true") {
        return;
      }

      form.setAttribute("aria-busy", "true");
      button.disabled = true;

      $.ajax({
        url: form.action,
        method: "POST",
        data: $(form).serialize(),
        dataType: "json"
      }).done(function() {
        // The same page, now for a citizen whose account has the data.
        App.PollGate.keepPlace();
        window.location.reload();
      }).fail(function(xhr) {
        var errors = xhr.responseJSON && xhr.responseJSON.errors;

        form.removeAttribute("aria-busy");
        button.disabled = false;
        App.PollGate.report(form, errors && errors.length ? errors : [form.getAttribute("data-failed")]);
      });
    },

    // Where the citizen stood when saving: the page drawn again begins there, not at its top.
    keepPlace: function() {
      try {
        window.sessionStorage.setItem(App.PollGate.place, JSON.stringify({
          path: window.location.pathname, top: window.pageYOffset
        }));
      } catch (error) {
        return;
      }
    },

    returnToPlace: function() {
      var kept;

      try {
        kept = JSON.parse(window.sessionStorage.getItem(App.PollGate.place));
        window.sessionStorage.removeItem(App.PollGate.place);
      } catch (error) {
        return;
      }

      if (kept && kept.path === window.location.pathname) {
        window.requestAnimationFrame(function() {
          window.scrollTo(0, kept.top);
        });
      }
    },

    report: function(form, messages) {
      var box = form.querySelector(".js-poll-gate-errors");

      box.textContent = "";
      messages.forEach(function(message) {
        var line = document.createElement("p");
        line.textContent = message;
        box.appendChild(line);
      });
      box.hidden = false;
      box.focus();
    }
  };
}).call(this);
