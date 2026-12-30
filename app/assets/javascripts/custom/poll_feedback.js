(function() {
  "use strict";

  // What the poll page says back while a citizen answers (decided in round 7, see
  // galerie/abstimmungen/ENTSCHEIDUNGEN.md): at the question, briefly "Gespeichert",
  // then "Beantwortet" for as long as it holds an answer; an answer that did not
  // save says so and stays until it is tried again. A mandatory question left open is
  // shown, not just blocked: "Weiter" and "Abschließen" lead to it. After a single
  // choice in the list the page moves on to the next question.
  //
  // An answer looks chosen the moment it is clicked, before the server has stored it:
  // the button takes the look and the pressed state the answer will have, and what the
  // server draws afterwards replaces it. A click on another answer of the same question
  // while one is on its way waits for its turn and is shown at once as well; if storing
  // fails, everything shown ahead of the server is taken back. Points and map points
  // still go one at a time: a second click while one is on its way is dropped.
  //
  // In the table of a matrix question (round 17) the row never changes its height: no
  // "Gespeichert" beside the row, the box that was ticked answers itself with a short
  // ring, a screen reader hears "Gespeichert" from the line the table keeps for it, and
  // an answer that did not save gets a line of its own under the row.
  //
  // The answers are sent by jquery-ujs and drawn again by polls/questions/answers.js.erb,
  // which replaces the inside of "#<question>_answers"; that block itself stays.
  var SAVED_MS = 1600;
  var ADVANCE_MS = 650;
  var DOUBLE_CLICK_MS = 500;
  var PLAIN = "form.js-question-answer button.button, form.js-question-answer button.rating-scale-button";

  App.PollFeedback = {
    texts: {},
    lastClick: null,
    retryButtons: {},
    // Per answers block: the clicks waiting for their turn, and how to take back what
    // is shown ahead of the server.
    pending: {},
    replaying: null,

    initialize: function() {
      App.PollFeedback.destroy();

      var root = App.PollFeedback.root();
      if (!root) {
        return;
      }

      App.PollFeedback.pending = {};
      App.PollFeedback.replaying = null;

      try {
        App.PollFeedback.texts = JSON.parse(root.dataset.feedback || "{}");
      } catch (error) { // eslint-disable-line no-unused-vars
        App.PollFeedback.texts = {};
      }

      document.addEventListener("click", App.PollFeedback.onClickCapture, true);
      $(document).on("click.pollFeedback", ".js-poll-share", App.PollFeedback.onShare);
      $(document).on("ajax:send.pollFeedback", ".dt-poll-questions form", App.PollFeedback.onSend);
      $(document).on("click.pollFeedback", ".js-poll-retry", App.PollFeedback.onRetry);
      $(document).on("click.pollFeedback", ".js-poll-open-link", App.PollFeedback.onOpenLink);

      App.PollFeedback.refresh();
    },

    destroy: function() {
      document.removeEventListener("click", App.PollFeedback.onClickCapture, true);
      $(document).off(".pollFeedback");
    },

    root: function() {
      return document.querySelector(".dt-poll-questions");
    },

    // "Weitersagen" on the card after "Abschließen": the share sheet of the phone where
    // there is one, otherwise the address goes to the clipboard and the tile says so.
    onShare: function(event) {
      var button = event.currentTarget;
      var url = button.getAttribute("data-url");
      var status = button.querySelector(".js-poll-share-status");

      if (navigator.share) {
        navigator.share({ title: button.getAttribute("data-title"), url: url }).catch(function() {});
        return;
      }

      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(url).then(function() {
          if (status) {
            status.textContent = button.getAttribute("data-copied");
          }
        }, function() {});
      }
    },

    reducedMotion: function() {
      return window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    },

    answersBoxOf: function(element) {
      return element && element.closest("[id$='_answers']");
    },

    // Runs before jquery-ujs sees the click: remembers which answer was clicked. While
    // the question's last answer is still on its way the click is not sent: an answer
    // button waits for its turn, anything else is dropped.
    onClickCapture: function(event) {
      var button = event.target.closest && event.target.closest("button, input[type=submit]");
      if (!button || !button.form) {
        return;
      }

      var form = button.form;
      if (!form.closest(".dt-poll-questions") || form.classList.contains("js-poll-open-answer-autosave")) {
        return;
      }

      var box = App.PollFeedback.answersBoxOf(form);
      if (box && box.classList.contains("-saving")) {
        event.preventDefault();
        event.stopImmediatePropagation();
        App.PollFeedback.enqueue(box, button, event.detail > 0);
        return;
      }

      var replaying = App.PollFeedback.replaying;
      App.PollFeedback.lastClick = { button: button, pointer: replaying ? replaying.pointer : event.detail > 0 };
    },

    // An answer button as opposed to the points of a weighted answer or a map point.
    isPlain: function(button) {
      return !!(button && button.matches && button.matches(PLAIN));
    },

    isPressed: function(button) {
      return button.getAttribute("aria-pressed") === "true";
    },

    plainButtons: function(box) {
      return Array.prototype.slice.call(box.querySelectorAll(PLAIN));
    },

    buttonFor: function(box, answerId) {
      return App.PollFeedback.plainButtons(box).filter(function(button) {
        return button.form.dataset.answerId === String(answerId);
      })[0];
    },

    pendingFor: function(box) {
      var all = App.PollFeedback.pending;
      if (!all[box.id]) {
        all[box.id] = { queue: [], undo: [], focusIndex: null, lastAnswerId: null, lastAt: 0 };
      }
      return all[box.id];
    },

    // How many answers the question allows, where it allows several.
    maxOf: function(box) {
      var count = box.querySelector(".dt-answers-count");
      var max = count ? Number(count.dataset.max) : 0;

      return box.querySelector(".poll-question-answers.-multi") && max > 0 ? max : null;
    },

    // The answers that look chosen, and what the server counts besides them (a free
    // text counts against the maximum like any other answer).
    chosenCount: function(box) {
      var count = box.querySelector(".dt-answers-count");
      var stored = box.querySelectorAll("form.js-question-answer.js-question-answered").length;
      var besides = count ? Math.max(0, Number(count.dataset.count) - stored) : 0;

      return App.PollFeedback.plainButtons(box).filter(App.PollFeedback.isPressed).length + besides;
    },

    // The same answer clicked twice in one go is one click, not a choice taken back.
    isDoubleClick: function(state, answerId) {
      return state.lastAnswerId === answerId && Date.now() - state.lastAt < DOUBLE_CLICK_MS;
    },

    remember: function(state, answerId) {
      state.lastAnswerId = answerId;
      state.lastAt = Date.now();
    },

    // A click on an answer while the one before is on its way: shown at once, sent
    // when the answers have come back.
    enqueue: function(box, button, pointer) {
      if (!App.PollFeedback.isPlain(button) || button.disabled) {
        return;
      }

      var state = App.PollFeedback.pendingFor(box);
      var answerId = button.form.dataset.answerId;
      var want = !App.PollFeedback.isPressed(button);

      if (App.PollFeedback.isDoubleClick(state, answerId)) {
        return;
      }
      if (!App.PollFeedback.show(box, button, want)) {
        return;
      }

      App.PollFeedback.remember(state, answerId);
      state.focusIndex = Array.prototype.indexOf.call(box.querySelectorAll("button"), button);
      state.queue.push({ answerId: answerId, want: want, pointer: pointer });
    },

    // Keeps what an element looked like, so that it can be put back.
    keep: function(state, element, withText) {
      state.undo.push({
        element: element,
        className: element.className,
        pressed: element.getAttribute("aria-pressed"),
        disabled: element.disabled,
        text: withText ? element.textContent : null
      });
    },

    paint: function(state, button, chosen) {
      App.PollFeedback.keep(state, button);

      if (button.classList.contains("rating-scale-button")) {
        button.classList.toggle("rating-scale-button--answered", chosen);
      } else {
        button.classList.toggle("answered", chosen);
        button.classList.toggle("secondary", !chosen);
        button.classList.toggle("hollow", !chosen);
      }
      button.setAttribute("aria-pressed", chosen ? "true" : "false");
    },

    // Draws an answer the way the server will: chosen or not, the answer chosen before
    // taken back where only one is allowed, and the answers left over switched off where
    // the maximum is reached. Returns false where the choice is not to be had.
    show: function(box, button, chosen) {
      var feedback = App.PollFeedback;
      var state = feedback.pendingFor(box);
      var max = feedback.maxOf(box);
      var others = feedback.plainButtons(box).filter(function(other) {
        return other !== button;
      });

      if (chosen && max && feedback.chosenCount(box) >= max) {
        return false;
      }

      feedback.paint(state, button, chosen);

      if (!max) {
        if (chosen) {
          others.filter(feedback.isPressed).forEach(function(other) {
            feedback.paint(state, other, false);
          });
        }
        return true;
      }

      var full = feedback.chosenCount(box) >= max;
      others.forEach(function(other) {
        if (!feedback.isPressed(other) && other.disabled !== full) {
          feedback.keep(state, other);
          other.disabled = full;
        }
      });

      return true;
    },

    // The points of a weighted answer the way the server will draw them.
    showPoints: function(box, button) {
      var points = button.closest(".dt-points");
      var weight = Number(button.value);
      if (!points || button.value === "" || isNaN(weight)) {
        return;
      }

      var state = App.PollFeedback.pendingFor(box);
      App.PollFeedback.keep(state, points);
      points.classList.toggle("-on", weight > 0);

      Array.prototype.forEach.call(points.querySelectorAll(".dt-points--dot"), function(dot, index) {
        App.PollFeedback.keep(state, dot);
        dot.classList.toggle("-on", index < weight);
        dot.setAttribute("aria-pressed", index < weight ? "true" : "false");
      });

      var value = points.querySelector(".dt-points--value");
      if (value) {
        App.PollFeedback.keep(state, value, true);
        value.textContent = weight;
      }
    },

    // Storing failed: back to what the server drew last, and nothing waits any more.
    takeBack: function(box) {
      var state = App.PollFeedback.pendingFor(box);

      state.undo.reverse().forEach(function(entry) {
        entry.element.className = entry.className;
        entry.element.disabled = entry.disabled;
        if (entry.pressed === null) {
          entry.element.removeAttribute("aria-pressed");
        } else {
          entry.element.setAttribute("aria-pressed", entry.pressed);
        }
        if (entry.text !== null) {
          entry.element.textContent = entry.text;
        }
      });

      state.undo = [];
      state.queue = [];
      state.focusIndex = null;
    },

    // The answers have come back from the server: sends the next click that waited and
    // shows the ones behind it on the answers just drawn.
    sendNext: function(box) {
      var feedback = App.PollFeedback;
      var state = feedback.pendingFor(box);
      state.undo = [];

      while (state.queue.length > 0 && !box.classList.contains("-saving")) {
        var item = state.queue.shift();
        var button = feedback.buttonFor(box, item.answerId);

        if (button && !button.disabled && feedback.isPressed(button) !== item.want) {
          feedback.replaying = item;
          button.click();
          feedback.replaying = null;
        }
      }

      state.queue = state.queue.filter(function(item) {
        var button = feedback.buttonFor(box, item.answerId);

        return !!button && !button.disabled && feedback.show(box, button, item.want);
      });
    },

    onSend: function(event, xhr) {
      var form = event.target.closest("form");
      if (!form || !xhr || !xhr.done) {
        return;
      }

      if (form.classList.contains("js-poll-open-answer-autosave")) {
        xhr.always(function() {
          App.PollFeedback.refresh();
        });
        return;
      }

      var box = App.PollFeedback.answersBoxOf(form);
      if (!box) {
        return;
      }

      var click = App.PollFeedback.lastClick;
      App.PollFeedback.lastClick = null;
      if (click && click.button.form !== form) {
        click = null;
      }

      var buttons = Array.prototype.slice.call(box.querySelectorAll("button"));
      var index = click ? buttons.indexOf(click.button) : -1;
      var hadFocus = click && document.activeElement === click.button;
      var hadAnswer = !!box.querySelector(".js-question-answered");
      var state = App.PollFeedback.pendingFor(box);

      box.classList.add("-saving");
      box.setAttribute("aria-busy", "true");
      if (click) {
        click.button.classList.add("-busy");
      }

      // What the answer will look like, at once.
      if (click && App.PollFeedback.isPlain(click.button)) {
        App.PollFeedback.remember(state, form.dataset.answerId);
        App.PollFeedback.show(box, click.button, !App.PollFeedback.isPressed(click.button));
      } else if (click) {
        App.PollFeedback.showPoints(box, click.button);
      }

      var settle = function() {
        box.classList.remove("-saving");
        box.removeAttribute("aria-busy");
        if (click) {
          click.button.classList.remove("-busy");
        }
      };

      xhr.done(function() {
        // The keyboard follows the answer clicked last, also one that still waits.
        var focusIndex = state.focusIndex === null ? (hadFocus ? index : -1) : state.focusIndex;
        state.focusIndex = null;

        settle();
        App.PollFeedback.flash(box.id, index);
        if (focusIndex >= 0) {
          App.PollFeedback.restoreFocus(box, focusIndex);
        }
        if (click && click.pointer && !hadAnswer) {
          App.PollFeedback.advanceFrom(box);
        }
        App.PollFeedback.sendNext(box);
      });

      xhr.fail(function() {
        settle();
        App.PollFeedback.takeBack(box);
        App.PollFeedback.showError(box.id, click && click.button);
      });
    },

    stateFor: function(id) {
      return document.querySelector(".js-poll-state[data-for='" + id + "']");
    },

    // The row of a matrix question that is drawn as a table right now.
    inTable: function(element) {
      var matrix = element && element.closest(".dt-matrix");
      return !!(matrix && App.PollMatrix && App.PollMatrix.isTable(matrix));
    },

    // The box that was clicked, drawn again by the answer: a short ring around it.
    pulse: function(id, index) {
      var box = document.getElementById(id);
      var button = box && box.querySelectorAll("button")[index];
      if (!button) {
        return;
      }

      button.classList.remove("-just-saved");
      button.getBoundingClientRect();
      button.classList.add("-just-saved");
      button.addEventListener("animationend", function() {
        button.classList.remove("-just-saved");
      }, { once: true });
    },

    // "<row>: Gespeichert" in the line of the table only a screen reader gets.
    announce: function(state) {
      var live = state.closest(".dt-matrix").querySelector(".js-matrix-live");
      if (!live) {
        return;
      }

      var title = state.closest(".dt-matrix--row").querySelector(".poll-question--nested-question-title");
      clearTimeout(live.clearTimer);
      live.textContent = (title ? title.textContent.trim() + ": " : "") + (App.PollFeedback.texts.saved || "");
      live.clearTimer = setTimeout(function() {
        live.textContent = "";
      }, SAVED_MS);
    },

    // "Gespeichert" for a moment, then whatever the question holds.
    flash: function(id, index) {
      var state = App.PollFeedback.stateFor(id);
      delete App.PollFeedback.retryButtons[id];

      if (state && App.PollFeedback.inTable(state)) {
        clearTimeout(state.flashTimer);
        delete state.dataset.flash;
        delete state.dataset.error;
        App.PollFeedback.refresh();
        App.PollFeedback.pulse(id, index);
        App.PollFeedback.announce(state);
        return;
      }

      if (state) {
        clearTimeout(state.flashTimer);
        delete state.dataset.error;
        state.dataset.flash = "true";
        state.className = "poll-question--state js-poll-state -saved";
        state.textContent = App.PollFeedback.texts.saved || "";

        state.flashTimer = setTimeout(function() {
          delete state.dataset.flash;
          App.PollFeedback.refresh();
        }, SAVED_MS);
      }

      App.PollFeedback.refresh();
    },

    showError: function(id, button) {
      var state = App.PollFeedback.stateFor(id);
      if (!state) {
        return;
      }

      clearTimeout(state.flashTimer);
      delete state.dataset.flash;
      state.dataset.error = "true";
      state.parentNode.classList.add("-has-error");
      state.className = "poll-question--state js-poll-state -error";
      state.textContent = "";

      var message = document.createElement("span");
      message.textContent = App.PollFeedback.texts.error || "";
      state.appendChild(message);

      if (button) {
        App.PollFeedback.retryButtons[id] = button;

        var retry = document.createElement("button");
        retry.type = "button";
        retry.className = "poll-question--retry js-poll-retry";
        retry.dataset.for = id;
        retry.textContent = App.PollFeedback.texts.retry || "";
        state.appendChild(retry);
      }
    },

    onRetry: function(event) {
      var id = event.currentTarget.dataset.for;
      var button = App.PollFeedback.retryButtons[id];
      var state = App.PollFeedback.stateFor(id);

      if (state) {
        delete state.dataset.error;
      }
      delete App.PollFeedback.retryButtons[id];
      App.PollFeedback.refresh();

      if (button && document.body.contains(button) && !button.disabled) {
        button.click();
      }
    },

    // The line at every question, and the marks on mandatory questions that have
    // since been answered. Called after every answer and after every map point.
    refresh: function() {
      document.querySelectorAll(".dt-poll-questions .js-poll-state").forEach(function(state) {
        App.PollFeedback.showChosen(state);
        state.parentNode.classList.toggle("-has-error", !!state.dataset.error);
        if (state.dataset.flash || state.dataset.error) {
          return;
        }

        var box = document.getElementById(state.dataset.for);
        var done = !!(box && box.querySelector(".js-question-answered"));

        state.className = "poll-question--state js-poll-state" + (done ? " -done" : "");
        state.textContent = done ? (App.PollFeedback.texts.answered || "") : "";
      });

      document.querySelectorAll(".dt-poll-questions .-missing").forEach(function(item) {
        if (item.querySelector(".js-question-answered")) {
          App.PollFeedback.unmark(item);
        }
      });

      var note = document.querySelector(".js-poll-finish-note");
      if (note && App.PollFeedback.openMandatory(App.PollFeedback.root()).length === 0) {
        note.remove();
      }
    },

    // "1 gewählt" in the line above the answers, taken from the counter the answers
    // bring along (drawn again after every answer); nothing while none is chosen.
    showChosen: function(state) {
      var box = document.getElementById(state.dataset.for);
      var count = box && box.querySelector(".dt-answers-count");
      var chosen = state.parentNode.querySelector(".js-poll-chosen");

      if (!count || Number(count.dataset.count) === 0) {
        if (chosen) {
          chosen.remove();
        }
        return;
      }

      if (!chosen) {
        chosen = document.createElement("span");
        chosen.className = "poll-question--chosen js-poll-chosen";
        state.parentNode.insertBefore(chosen, state);
      }
      chosen.textContent = count.dataset.short || "";
    },

    restoreFocus: function(box, index) {
      var buttons = box.querySelectorAll("button");
      var target = buttons[index];

      if (!target || target.disabled) {
        target = Array.prototype.filter.call(buttons, function(button) {
          return !button.disabled;
        })[0];
      }

      if (target) {
        target.focus({ preventScroll: true });
      }
    },

    // The mandatory questions in scope (the visible step of the wizard, or the whole
    // list) that hold no answer yet.
    openMandatory: function(scope) {
      if (!scope) {
        return [];
      }

      var selector = ".js-poll-question[data-answer-mandatory='true'], " +
                     ".poll-question--nested-question[data-answer-mandatory='true']";

      return Array.prototype.filter.call(scope.querySelectorAll(selector), function(item) {
        return !item.querySelector(".js-question-answered");
      });
    },

    // Called before going on ("Weiter", "Abschließen"). With mandatory questions open
    // it marks them, takes the citizen to the first one and returns true.
    blockIfOpen: function(scope, button) {
      var open = App.PollFeedback.openMandatory(scope);
      var oldNote = document.querySelector(".js-poll-finish-note");

      if (open.length === 0) {
        if (oldNote) {
          oldNote.remove();
        }
        return false;
      }

      open.forEach(App.PollFeedback.mark);

      if (button && button.parentNode) {
        var texts = App.PollFeedback.texts;
        var note = oldNote || document.createElement("p");
        note.className = "dt-poll-finish--note js-poll-finish-note";
        note.setAttribute("role", "status");
        var text = open.length === 1 ? texts.open_one : texts.open_other;
        note.textContent = (text || "").replace("%{count}", open.length);
        if (!oldNote) {
          button.parentNode.insertBefore(note, button);
        }
      }

      App.PollFeedback.goTo(open[0]);
      return true;
    },

    mark: function(item) {
      if (item.classList.contains("-missing")) {
        return;
      }

      item.classList.add("-missing");
      if (App.PollMatrix) {
        App.PollMatrix.reveal(item);
      }

      var message = document.createElement("p");
      message.className = "poll-question--missing js-poll-missing";
      message.setAttribute("role", "alert");
      message.textContent = App.PollFeedback.texts.missing || "";

      // Read out with the answers, whenever the keyboard gets there.
      var box = App.PollFeedback.answersOf(item);
      if (box) {
        message.id = box.id + "_missing";
        box.setAttribute("aria-describedby", message.id);
      }

      var hint = item.querySelector(":scope > .poll-question--hint");
      if (hint) {
        hint.insertAdjacentElement("afterend", message);
      } else {
        item.insertBefore(message, item.firstChild);
      }
    },

    unmark: function(item) {
      item.classList.remove("-missing");
      var message = item.querySelector(":scope > .js-poll-missing");
      if (message) {
        message.remove();
      }

      var box = App.PollFeedback.answersOf(item);
      if (box) {
        box.removeAttribute("aria-describedby");
      }
    },

    // The answers of a question, of a sub-question or of a row of a matrix.
    answersOf: function(item) {
      return item.querySelector("[id$='_answers']");
    },

    // The first answer that can be reached right now. Not simply the first button of the
    // question: in a matrix that is the one that opens a row, hidden where the rows
    // stand in a table.
    firstControl: function(item) {
      var selector = "button:not(:disabled), textarea:not(:disabled), [tabindex='0']";
      var find = function(scope) {
        return Array.prototype.filter.call(scope.querySelectorAll(selector), function(control) {
          return control.getClientRects().length > 0;
        })[0];
      };
      var box = App.PollFeedback.answersOf(item);

      return (box && find(box)) || find(item);
    },

    // Scrolls a question into view and puts the keyboard on its first answer.
    goTo: function(item) {
      if (!item) {
        return;
      }

      // A row of a matrix question may be closed on a phone.
      if (App.PollMatrix) {
        App.PollMatrix.reveal(item);
      }

      item.scrollIntoView({ behavior: App.PollFeedback.reducedMotion() ? "auto" : "smooth", block: "start" });

      var control = App.PollFeedback.firstControl(item);
      if (control) {
        control.focus({ preventScroll: true });
      }

      item.classList.remove("-pinged");
      item.getBoundingClientRect();
      item.classList.add("-pinged");
    },

    // "Noch offen" in the side card: the link jumps to the question and marks it.
    onOpenLink: function(event) {
      var id = (event.currentTarget.getAttribute("href") || "").replace("#", "");
      var item = id && document.getElementById(id);
      if (!item) {
        return;
      }

      event.preventDefault();
      App.PollFeedback.openMandatory(item.parentNode).forEach(function(open) {
        if (open === item || item.contains(open)) {
          App.PollFeedback.mark(open);
        }
      });
      App.PollFeedback.goTo(item);
    },

    // After a first single choice in the list, on to the next question (or to the
    // button that ends the ballot). Not in the wizard, not from the keyboard, not
    // when the citizen changes an answer, and without motion where that is asked for.
    advanceFrom: function(box) {
      if (document.querySelector(".js-question-wizard")) {
        return;
      }

      var answers = box.querySelector(".poll-question-answers.regular");
      if (!answers || answers.classList.contains("-multi") || box.querySelector(".dt-points")) {
        return;
      }
      if (!box.querySelector(".js-question-answered")) {
        return;
      }

      var question = box.closest(".js-poll-question");
      if (!question || box.id !== question.id + "_answers") {
        return;
      }

      var all = Array.prototype.slice.call(document.querySelectorAll(".dt-poll-questions .js-poll-question"));
      var next = all[all.indexOf(question) + 1] || document.querySelector(".dt-poll-finish");
      if (!next) {
        return;
      }

      setTimeout(function() {
        if (next.getBoundingClientRect().top < window.innerHeight * 0.3) {
          return;
        }

        var behavior = App.PollFeedback.reducedMotion() ? "auto" : "smooth";
        next.scrollIntoView({ behavior: behavior, block: "start" });
      }, ADVANCE_MS);
    }
  };
}).call(this);
