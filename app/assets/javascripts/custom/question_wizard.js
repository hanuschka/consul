(function() {
  "use strict";

  // Which question follows which is the server's answer, not this file's. The order,
  // the contexted clones, the branching and the answer that ends a ballot all live in
  // Polls::BallotTraversalQuery, which the WhatsApp bot walks too; this used to carry
  // a map of the whole poll and work them out again from it, so every rule about
  // which questions a citizen is ever shown existed in two places.
  //
  // What is left here is presentation: which node is visible, where the citizen has
  // been, and how far along the bar sits.
  App.QuestionWizard = {
    questionIds: [],
    visited: [],
    step: 1,
    inFlight: false,

    initialize() {
      const $wizard = $(".js-question-wizard");
      const $body = $("body");

      $body.off("click.questionWizard");
      $body.on("click.questionWizard", ".js-poll-closing-note", this.onClosingNote.bind(this));
      $body.on("click.questionWizard", ".js-poll-review", this.reviewAnswers.bind(this));

      if ($wizard.length === 0) return;

      this.parseQuestionIds();
      this.visited = [];
      this.step = 1;
      this.inFlight = false;

      $wizard.off(".questionWizard");
      $wizard.on("click.questionWizard", ".js-question-wizard-prev", this.navigateToPrevQuestion.bind(this));
      $wizard.on("click.questionWizard", ".js-question-wizard-next", this.navigateToNextQuestion.bind(this));
      $wizard.on("click.questionWizard", ".js-question-wizard-go-to-start", this.goToStart.bind(this));

      const first = this.currentQuestion();
      if (!first) return;

      this.updateProgress();
      this.updateNavButtons();
      this.mandatoryQuestionActions();
    },

    // The ids the citizen's path held when the page was rendered, for the progress
    // bar and for going back to the start. Not a traversal: branching can make the
    // real walk shorter and a revealed question is not in it at all, which is why
    // the bar is capped rather than trusted.
    parseQuestionIds() {
      const wizard = document.querySelector(".js-question-wizard");
      const serialized = wizard ? wizard.dataset.wizardQuestionIds : null;

      try {
        this.questionIds = serialized ? JSON.parse(serialized) : [];
      } catch (error) {
        this.questionIds = [];
      }
    },

    nextButton() { return $(".js-question-wizard-next"); },
    closingNoteButton() { return $(".js-poll-closing-note"); },
    prevButton() { return $(".js-question-wizard-prev"); },
    goToStartButton() { return $(".js-question-wizard-go-to-start"); },

    currentQuestion() {
      return document.querySelector(".js-question-wizard .js-question-wizard-item.-visible");
    },

    getQuestionNode(id) {
      return document.querySelector(".js-question-wizard .js-question-wizard-item[data-question-id='" + id + "']");
    },

    questionIdOf(node) {
      return parseInt(node.dataset.questionId, 10);
    },

    navigateToNextQuestion() {
      const current = this.currentQuestion();
      if (!current || this.inFlight) return;
      if (App.PollFeedback && App.PollFeedback.blockIfOpen(current, null)) return;

      const url = current.dataset.nextUrl;
      if (!url) return;

      this.inFlight = true;
      this.nextButton().addClass("-loading").attr("aria-busy", "true");

      App.Ajax
        .request({ method: "GET", url: url, dataType: "json" })
        .done((response) => this.advanceTo(this.questionIdOf(current), response))
        .fail(() => this.onFetchFailed())
        .always(() => {
          this.inFlight = false;
          this.nextButton().removeClass("-loading").removeAttr("aria-busy");
        });
    },

    // No question back means the ballot ends here — the last one on the path, or one
    // whose answer terminated it. The button changes to say so rather than the
    // citizen being left tapping a "next" that does nothing.
    advanceTo(fromId, response) {
      if (!response || !response.question_id) {
        this.setHasNext(fromId, false);
        return;
      }

      const node = this.getQuestionNode(response.question_id) ||
        this.insertQuestion(response.html);

      if (!node) {
        this.onFetchFailed();
        return;
      }

      node.dataset.hasNext = response.has_next ? "true" : "false";

      this.visited.push(fromId);
      this.step += 1;
      const scrollY = window.scrollY;
      const height = this.questionsHeight();
      const leaving = this.leavingCopy();
      this.showNode(node);
      this.scrollToWizardTop(scrollY);
      this.glide(node, 1, height, leaving);
    },

    // Appended rather than slotted into a configured order: the order is the order
    // the citizen was walked through, and that is the order they go back through.
    insertQuestion(html) {
      const container = document.querySelector(".question-wizard--questions");
      if (!container || !html) return null;

      const wrapper = document.createElement("div");
      wrapper.innerHTML = html.trim();
      const node = wrapper.firstElementChild;
      if (!node) return null;

      container.appendChild(node);
      return node;
    },

    // Called from polls/questions/answers.js.erb after every recorded answer,
    // because an answer is what can change it: it may branch, it may end the ballot,
    // and it may reveal a question contextualised by the option just chosen.
    setHasNext(questionId, hasNext) {
      const node = this.getQuestionNode(questionId);
      if (!node) return;

      node.dataset.hasNext = hasNext ? "true" : "false";
      this.updateNavButtons();
    },

    navigateToPrevQuestion() {
      $("#closing-note").hide();
      if (this.visited.length === 0) return;

      const node = this.getQuestionNode(this.visited.pop());
      if (!node) return;

      this.step = Math.max(1, this.step - 1);
      const scrollY = window.scrollY;
      const height = this.questionsHeight();
      const leaving = this.leavingCopy();
      this.showNode(node);
      this.scrollToWizardTop(scrollY);
      this.glide(node, -1, height, leaving);
    },

    goToStart() {
      if (this.questionIds.length === 0) return;

      const first = this.getQuestionNode(this.questionIds[0]);
      if (!first) return;

      this.visited = [];
      this.step = 1;
      this.leaveClosingNote();
      const scrollY = window.scrollY;
      const height = this.questionsHeight();
      const leaving = this.leavingCopy();
      this.showNode(first);
      this.scrollToWizardTop(scrollY);
      this.glide(first, -1, height, leaving);
    },

    refreshMaps(node) {
      if (!node || !node.querySelector("[data-map]")) return;

      App.Map.refreshMapsIn(node);
      App.PollMapPoints.initialize();
    },

    onFetchFailed() {
      alert("Die nächste Frage konnte nicht geladen werden. Bitte versuchen Sie es erneut.");
      this.mandatoryQuestionActions();
    },

    showNode(node) {
      const current = this.currentQuestion();
      if (current) current.classList.remove("-visible");

      node.classList.add("-visible");
      node.classList.remove("-disabled");
      if (App.PollMatrix) App.PollMatrix.layoutIn(node);

      this.updateProgress();
      this.updateNavButtons();
      this.mandatoryQuestionActions();
      this.formatRatingScales();
      this.refreshMaps(node);
    },

    updateNavButtons() {
      const node = this.currentQuestion();
      if (!node) return;

      if (node.dataset.hasNext === "true") {
        this.nextButton().show();
        this.closingNoteButton().hide();
      } else {
        this.nextButton().hide();
        this.closingNoteButton().show();
      }

      if (this.visited.length > 0) {
        this.prevButton().show();
        this.goToStartButton().show();
      } else {
        this.prevButton().hide();
        this.goToStartButton().hide();
      }
    },

    // Counted in steps taken rather than read off a position in a list: a branching
    // ballot skips questions, and a contextualised one adds a question the list
    // rendered with the page never held. Capped at full for the same reason — the
    // total is what the path held at load, so the walk can outrun it.
    updateProgress() {
      const total = this.questionIds.length;
      if (total === 0) return;

      // In per cent: the bar stands twice on the page (above the question, and on a phone
      // in the bar at the lower edge), and the one hidden has no width to measure.
      const share = Math.min(this.step / total, 1);
      $(".js-question-wizard .js-question-wizard--progress-bar").css("width", (share * 100) + "%");

      // "Question 3 of 7"; a poll that branches says only "Question 3".
      const template = $(".js-question-wizard [data-step-template]").data("stepTemplate");
      if (template) {
        $(".js-question-wizard--step").text(
          template.replace("%{n}", Math.min(this.step, total)).replace("%{total}", total)
        );
      }
    },

    // "Ending" the list or a step of the wizard with a mandatory question open does not
    // happen; the citizen is taken to that question instead (App.PollFeedback).
    onClosingNote(event) {
      const scope = $(".js-question-wizard").length ? this.currentQuestion() : document.querySelector(".dt-poll-questions");
      const button = $(".js-question-wizard").length ? null : event.currentTarget;

      if (App.PollFeedback && App.PollFeedback.blockIfOpen(scope, button)) return;

      this.showClosingNote();
    },

    // A mandatory question left open no longer greys "Weiter" out without a word
    // (round 7): the button says it is not ready (aria-disabled), and a click on it
    // shows the question that is missing.
    mandatoryQuestionActions() {
      const $questionElement = $(this.currentQuestion()).find(".js-poll-question");
      const $nestedQuestions = $questionElement.find(".poll-question--nested-question");
      let open = false;

      if ($questionElement.data("answerMandatory") && $questionElement.find(".js-question-answered").length === 0) {
        open = true;
      }

      $nestedQuestions.each((index, nestedQuestion) => {
        if ($(nestedQuestion).data("answerMandatory") && $(nestedQuestion).find(".js-question-answered").length === 0) {
          open = true;
        }
      });

      [this.nextButton(), this.closingNoteButton()].forEach(($button) => {
        $button.prop("disabled", false).attr("aria-disabled", open ? "true" : null);
      });

      this.labelNextButton(open);
    },

    // What "Weiter" says (round 8): "Überspringen" while an optional question has no
    // answer, and light; "Weiter" once it has one, and strong, with one short pulse
    // the moment the answer is saved. With a mandatory question open it reads
    // "Weiter" and stays light: a click shows the question that is missing.
    labelNextButton(open) {
      const node = this.currentQuestion();
      const $wizard = $(".js-question-wizard");
      if (!node || $wizard.length === 0) return;

      const answered = !!node.querySelector(".js-question-answered");
      const label = answered || open ? $wizard.data("nextText") : $wizard.data("skipText");
      const $next = this.nextButton();

      $next.find(".js-wizard-next-label").text(label);
      $next.toggleClass("hollow", !answered);

      if (answered && node.dataset.wasAnswered === "false") {
        $next.removeClass("-pulse");
        $next.each((index, button) => button.offsetWidth);
        $next.addClass("-pulse");
      }

      node.dataset.wasAnswered = answered ? "true" : "false";
    },

    // The end (self-review 03.12.): the step line says "Fertig" over a full bar, the
    // bar at a phone's lower edge goes, and a button under the note leads back to the
    // answers, which can still be changed until the poll ends.
    showClosingNote() {
      const $wizard = $(".js-question-wizard");

      $(".poll-question").hide();
      $("#closing-note").show();
      this.fillDoneCount();
      this.closingNoteButton().hide();
      this.prevButton().hide();
      this.goToStartButton().hide();

      if ($wizard.length) {
        $wizard.addClass("-done");
        $(".js-question-wizard .js-question-wizard--progress-bar").css("width", "100%");
        $(".js-question-wizard--step").text($wizard.data("doneText"));
        this.scrollToWizardTop(window.scrollY);
      } else {
        $(".js-question-wizard--progress").hide();
        this.scrollToElement(document.getElementById("closing-note"));
      }

      const title = document.getElementById("poll-done-title");
      if (title) {
        title.focus({ preventScroll: true });
      }
    },

    // The closing card says how many questions are answered, as "Ihr Stand" does.
    fillDoneCount() {
      const line = document.querySelector(".js-poll-progress:not(.-compact) .dt-poll-progress--line");
      const text = line ? line.textContent.replace(/\s+/g, " ").trim() : "";
      $(".js-poll-done-count").text(text).prop("hidden", text === "");
    },

    leaveClosingNote() {
      $(".js-question-wizard").removeClass("-done");
      $("#closing-note").hide();
      $(".poll-question").not("#closing-note").css("display", "");
      $(".js-question-wizard--progress").css("display", "");
    },

    // Back from the closing note: the wizard starts at the first question again, the
    // list shows all questions and its button to finish.
    reviewAnswers() {
      if ($(".js-question-wizard").length) {
        this.goToStart();
        return;
      }

      this.leaveClosingNote();
      this.closingNoteButton().show();
      this.scrollToElement(document.querySelector(".dt-poll-questions .poll-question"));
    },

    scrollToElement(element) {
      if (!element) return;

      const reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      const top = element.getBoundingClientRect().top + window.scrollY - 100;
      window.scrollTo({ top: Math.max(0, top), behavior: reduce ? "auto" : "smooth" });
    },

    formatRatingScales() {
      if (App.PollsCustom && App.PollsCustom.formatVisibleRatingScalesAfterRepaint) {
        App.PollsCustom.formatVisibleRatingScalesAfterRepaint();
      }
    },

    // The page keeps still from step to step: where the top of the wizard already
    // stands in the upper part of the screen, only the question changes. It moves
    // once, to bring the wizard up, and never further than that. (The wizard is at
    // least a screen high, see answers.scss, so a shorter question does not pull the
    // page up either.)
    questionsHeight() {
      const container = document.querySelector(".question-wizard--questions");
      return container ? container.offsetHeight : 0;
    },

    glideAllowed() {
      if (!Element.prototype.animate) return false;
      return !(window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);
    },

    // A picture of the question being left, to slide it out over the new one: no ids,
    // no js- hooks, not to be reached by keyboard or screen reader.
    leavingCopy() {
      if (!this.glideAllowed()) return null;

      const old = this.currentQuestion();
      if (!old) return null;

      const copy = old.cloneNode(true);
      [copy, ...copy.querySelectorAll("*")].forEach((element) => {
        element.removeAttribute("id");
        [...element.classList].forEach((name) => {
          if (name.startsWith("js-")) element.classList.remove(name);
        });
      });
      copy.setAttribute("aria-hidden", "true");
      copy.inert = true;
      Object.assign(copy.style, {
        position: "absolute",
        top: `${old.offsetTop}px`,
        left: `${old.offsetLeft}px`,
        width: `${old.offsetWidth}px`,
        margin: "0",
        pointerEvents: "none"
      });
      return copy;
    },

    // Round 10 (1C): the questions are swiped like cards. The one being left moves out
    // over the full width while the new one moves in on the same stroke (forward from
    // the right, back from the left), cut off cleanly at the edge of the column; the
    // card takes its new height and the page its new place in the same stroke.
    // Nothing moves where reduced motion is asked for.
    swipeDuration: 440,
    swipeEasing: "cubic-bezier(0.65, 0, 0.35, 1)",

    glide(node, direction, fromHeight, leaving) {
      const container = document.querySelector(".question-wizard--questions");
      if (!container || !node || !this.glideAllowed()) {
        if (leaving) leaving.remove();
        return;
      }

      const timing = { duration: this.swipeDuration, easing: this.swipeEasing };
      const toHeight = container.offsetHeight;
      const shift = container.offsetWidth + 24;

      // "clip" rather than "hidden": the moving cards do not make the page wider, and
      // the column is not turned into a scrolling box for the moment.
      const clip = window.CSS && CSS.supports && CSS.supports("overflow", "clip") ? "clip" : "hidden";
      container.style.overflow = clip;

      const height = container.animate([
        { height: `${fromHeight || toHeight}px` },
        { height: `${toHeight}px` }
      ], timing);

      if (leaving) {
        container.appendChild(leaving);
        leaving.animate([
          { transform: "none" },
          { transform: `translateX(${-shift * direction}px)` }
        ], Object.assign({}, timing, { fill: "forwards" }))
          .finished.then(() => leaving.remove(), () => leaving.remove());
      }

      node.animate([
        { transform: `translateX(${shift * direction}px)` },
        { transform: "none" }
      ], timing);

      const release = () => { container.style.overflow = ""; };
      height.finished.then(release, release);
    },

    // The page moves in the same stroke as the cards, so the eye follows one movement.
    // Given up as soon as the citizen scrolls themselves.
    scrollWindowTo(target, duration) {
      const from = window.scrollY;
      if (Math.abs(target - from) < 2) return;

      const start = performance.now();
      let last = from;
      const ease = (p) => (p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2);
      const step = (now) => {
        if (Math.abs(window.scrollY - last) > 2) return;
        const p = Math.min(1, (now - start) / duration);
        last = Math.round(from + (target - from) * ease(p));
        window.scrollTo(0, last);
        if (p < 1) window.requestAnimationFrame(step);
      };
      window.requestAnimationFrame(step);
    },

    // Where the page stands after a step, without jumping. Where the head of the ballot
    // takes up no more than half the screen (a large screen), every question starts at
    // the top of the page, with the head in view. Elsewhere (a laptop, a phone) it brings the step line up under
    // the menu, unless it is there already. In both cases the wizard is held just high
    // enough that the page cannot get shorter under the reader and pull itself up.
    // scrollY is where the page stood before the question changed.
    scrollToWizardTop(scrollY) {
      const wizard = document.querySelector(".js-question-wizard");
      if (!wizard) return;

      const from = typeof scrollY === "number" ? scrollY : window.scrollY;
      const offset = 100;
      const height = window.innerHeight;

      wizard.style.minHeight = "";
      const wizardTop = wizard.getBoundingClientRect().top + window.scrollY;
      const top = wizardTop - from;

      let target;
      if (wizardTop <= height * 0.5) {
        target = 0;
      } else {
        target = top >= offset - 40 && top <= height * 0.4 ? from : wizardTop - offset;
      }

      // The document is never shorter than the window, so one pass can fall short.
      for (let pass = 0; pass < 3; pass += 1) {
        const missing = target + height - document.documentElement.scrollHeight;
        if (missing <= 0) break;
        wizard.style.minHeight = (wizard.offsetHeight + missing) + "px";
      }

      window.scrollTo({ top: from, behavior: "auto" });
      if (target === from) return;

      if (this.glideAllowed()) {
        this.scrollWindowTo(target, this.swipeDuration);
      } else {
        window.scrollTo({ top: target, behavior: "auto" });
      }
    }
  };
}).call(this);
