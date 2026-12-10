(function() {
  "use strict";

  // The large view of an answer on the poll page (decided in round 11, question 4, see
  // galerie/abstimmungen/ENTSCHEIDUNGEN.md): the round button in a picture, or "Mehr
  // Infos" in a text row, opens a window with the picture, the description and the
  // choice; the arrows lead through the answers of the same question.
  //
  // Every answer brings its own <dialog> (polls/questions/_answer_view). The window
  // does not answer by itself: it clicks the button of the answer on the page behind,
  // so saving, limits and feedback stay in one place (jquery-ujs, App.PollFeedback),
  // and reads its own state from that button, again after every redraw of the answers.
  App.PollAnswerView = {
    current: null,
    ids: [],
    observer: null,
    pressedOn: null,
    touch: null,
    saved: null,

    initialize: function() {
      var view = App.PollAnswerView;
      view.destroy();

      if (!document.querySelector(".js-answer-view")) {
        return;
      }

      $(document).on("click.pollAnswerView", "[data-answer-view]", view.onTrigger);
      $(document).on("click.pollAnswerView", ".js-answer-view-close", view.close);
      $(document).on("click.pollAnswerView", ".js-answer-view-prev", function() {
        view.step(-1, true);
      });
      $(document).on("click.pollAnswerView", ".js-answer-view-next", function() {
        view.step(1, true);
      });
      $(document).on("click.pollAnswerView", ".js-answer-view-choose", view.onChoose);
      $(document).on("click.pollAnswerView", ".js-answer-view-thumb", view.onThumb);
      $(document).on("mousedown.pollAnswerView", ".js-answer-view", function(event) {
        view.pressedOn = event.target;
      });
      $(document).on("click.pollAnswerView", ".js-answer-view", view.onBackdrop);
      $(document).on("keydown.pollAnswerView", ".js-answer-view", view.onKey);
      document.addEventListener("touchstart", view.onTouchStart, { passive: true });
      document.addEventListener("touchend", view.onTouchEnd, { passive: true });
    },

    destroy: function() {
      var view = App.PollAnswerView;

      $(document).off(".pollAnswerView");
      document.removeEventListener("touchstart", view.onTouchStart);
      document.removeEventListener("touchend", view.onTouchEnd);

      var open = view.current;
      view.current = null;
      if (open && open.open) {
        open.close();
      }
      view.release();
    },

    viewOf: function(id) {
      return document.getElementById("answer-view-" + id);
    },

    onTrigger: function(event) {
      var view = App.PollAnswerView;
      var dialog = view.viewOf(this.getAttribute("data-answer-view"));
      if (!dialog || !dialog.showModal) {
        return;
      }

      event.preventDefault();

      var group = this.closest(".poll-question-answers");
      var triggers = group ? group.querySelectorAll("[data-answer-view]") : [this];

      view.ids = [];
      Array.prototype.forEach.call(triggers, function(trigger) {
        var id = trigger.getAttribute("data-answer-view");
        if (view.ids.indexOf(id) < 0 && view.viewOf(id)) {
          view.ids.push(id);
        }
      });

      view.show(dialog, true);
    },

    show: function(dialog, fresh) {
      var view = App.PollAnswerView;
      var previous = view.current;

      view.current = dialog;
      if (previous && previous !== dialog && previous.open) {
        previous.close();
      }
      if (!previous) {
        view.hold();
      }

      if (!dialog.answerViewBound) {
        dialog.answerViewBound = true;
        dialog.addEventListener("close", view.onClose);
      }

      if (!dialog.open) {
        dialog.showModal();
      }

      var body = dialog.querySelector(".dt-answer-view--body");
      if (body) {
        body.scrollTop = 0;
      }

      view.paging(dialog);
      view.watch(dialog);
      view.sync();
      view.ahead(dialog);

      if (fresh) {
        view.level();
      }

      if (fresh && dialog.animate && !view.reducedMotion()) {
        dialog.animate(
          [{ opacity: 0, transform: "translateY(14px)" }, { opacity: 1, transform: "none" }],
          { duration: 180, easing: "ease-out" }
        );
      }
    },

    close: function() {
      var dialog = App.PollAnswerView.current;
      if (dialog && dialog.open) {
        dialog.close();
      }
    },

    // Fires for Esc, for × and for a click beside the window alike, and also for the
    // window left behind when the arrows lead on: then another one is current.
    onClose: function(event) {
      var view = App.PollAnswerView;
      var dialog = event.currentTarget;
      if (dialog.open || view.current !== dialog) {
        return;
      }

      view.current = null;
      view.release();

      var id = dialog.getAttribute("data-answer-id");
      var trigger = document.querySelector("[data-answer-view='" + id + "']");
      if (!trigger) {
        return;
      }

      trigger.focus({ preventScroll: true });

      var box = trigger.getBoundingClientRect();
      if (box.top < 0 || box.bottom > window.innerHeight) {
        trigger.scrollIntoView({ block: "center", behavior: "auto" });
      }
    },

    // A click on the dimmed page closes; one that began inside the window (marking
    // text and letting go outside) does not.
    onBackdrop: function(event) {
      var view = App.PollAnswerView;
      var pressedOn = view.pressedOn;
      view.pressedOn = null;

      if (event.target === this && (pressedOn === null || pressedOn === this)) {
        view.close();
      }
    },

    onKey: function(event) {
      if (event.altKey || event.ctrlKey || event.metaKey) {
        return;
      }
      if (event.target.closest("input, textarea, select")) {
        return;
      }

      if (event.key === "ArrowLeft") {
        event.preventDefault();
        App.PollAnswerView.step(-1, false);
      } else if (event.key === "ArrowRight") {
        event.preventDefault();
        App.PollAnswerView.step(1, false);
      }
    },

    onTouchStart: function(event) {
      var stage = event.target.closest && event.target.closest(".dt-answer-view--stage:not(.-frame)");
      var touch = event.touches.length === 1 && event.touches[0];

      App.PollAnswerView.touch = stage && touch ? { x: touch.clientX, y: touch.clientY } : null;
    },

    onTouchEnd: function(event) {
      var view = App.PollAnswerView;
      var start = view.touch;
      view.touch = null;
      if (!start || !event.changedTouches.length) {
        return;
      }

      var dx = event.changedTouches[0].clientX - start.x;
      var dy = event.changedTouches[0].clientY - start.y;
      if (Math.abs(dx) > 48 && Math.abs(dx) > Math.abs(dy) * 1.5) {
        view.step(dx < 0 ? 1 : -1, false);
      }
    },

    step: function(delta, fromButton) {
      var view = App.PollAnswerView;
      var dialog = view.current;
      if (!dialog || view.ids.length < 2) {
        return;
      }

      var index = view.ids.indexOf(dialog.getAttribute("data-answer-id"));
      if (index < 0) {
        return;
      }

      var next = view.viewOf(view.ids[(index + delta + view.ids.length) % view.ids.length]);
      if (!next) {
        return;
      }

      view.show(next, false);

      // Whoever pages with an arrow button stays on that arrow.
      if (fromButton) {
        var arrow = next.querySelector(delta < 0 ? ".js-answer-view-prev" : ".js-answer-view-next");
        if (arrow) {
          arrow.focus();
        }
      }
    },

    paging: function(dialog) {
      var view = App.PollAnswerView;
      var index = view.ids.indexOf(dialog.getAttribute("data-answer-id"));
      var several = view.ids.length > 1 && index >= 0;

      var arrows = dialog.querySelectorAll(".js-answer-view-prev, .js-answer-view-next");
      Array.prototype.forEach.call(arrows, function(arrow) {
        arrow.hidden = !several;
      });

      var position = dialog.querySelector(".js-answer-view-position");
      if (!position) {
        return;
      }

      position.hidden = !several;
      if (several) {
        position.textContent = (position.getAttribute("data-template") || "{n} / {total}")
          .replace("{n}", index + 1).replace("{total}", view.ids.length);
      }
    },

    // All windows of one question get one size, the largest any of them needs, and
    // one height of the head. Paging then changes what the window shows; the window,
    // the picture, the arrows and the button stay where they are.
    level: function() {
      var view = App.PollAnswerView;
      var current = view.current;
      if (!current) {
        return;
      }

      var views = view.ids.map(view.viewOf).filter(Boolean);
      var heads = views.map(function(dialog) {
        return dialog.querySelector(".dt-answer-view--head");
      });
      var wide = views.some(function(dialog) {
        return !dialog.classList.contains("-plain");
      });

      views.forEach(function(dialog, index) {
        dialog.classList.toggle("-wide", wide);
        dialog.style.height = "";
        heads[index].style.minHeight = "";
        view.paging(dialog);
        view.syncOne(dialog);
      });

      // The closed ones are laid out unseen in the width of the open one.
      var width = current.offsetWidth;
      views.forEach(function(dialog) {
        if (dialog !== current) {
          dialog.style.width = width + "px";
          dialog.classList.add("-measuring");
        }
      });

      var headHeight = Math.max.apply(null, heads.map(function(head) {
        return head.offsetHeight;
      }));
      heads.forEach(function(head) {
        head.style.minHeight = headHeight + "px";
      });

      var height = Math.max.apply(null, views.map(function(dialog) {
        return dialog.offsetHeight;
      }));
      views.forEach(function(dialog) {
        dialog.classList.remove("-measuring");
        dialog.style.width = "";
        dialog.style.height = height + "px";
      });
    },

    onResize: function() {
      var view = App.PollAnswerView;
      if (view.resizing || !view.current) {
        return;
      }

      view.resizing = window.requestAnimationFrame(function() {
        view.resizing = null;
        view.level();
      });
    },

    // The pictures of the neighbours load now, not when an arrow leads to them.
    ahead: function(dialog) {
      var view = App.PollAnswerView;
      var count = view.ids.length;
      var index = view.ids.indexOf(dialog.getAttribute("data-answer-id"));
      if (index < 0 || count < 2) {
        return;
      }

      [-1, 1].forEach(function(delta) {
        var near = view.viewOf(view.ids[(index + delta + count) % count]);
        var image = near && near.querySelector(".js-answer-view-image");
        if (image && image.getAttribute("loading") === "lazy") {
          image.setAttribute("loading", "eager");
        }
      });
    },

    // The button of this answer on the page behind, if it can be chosen there.
    sourceOf: function(dialog) {
      var id = dialog.getAttribute("data-answer-id");
      var forms = ".dt-poll-questions form.js-question-answer";
      var form = document.querySelector(forms + "[data-answer-id='" + id + "']");

      return form && form.querySelector("button.button");
    },

    sync: function() {
      var view = App.PollAnswerView;
      if (view.current) {
        view.syncOne(view.current);
      }
    },

    syncOne: function(dialog) {
      var view = App.PollAnswerView;
      var foot = dialog.querySelector(".js-answer-view-foot");
      var choose = dialog.querySelector(".js-answer-view-choose");
      if (!foot || !choose) {
        return;
      }

      var source = view.sourceOf(dialog);
      foot.hidden = !source;
      if (!source) {
        return;
      }

      var chosen = source.classList.contains("answered");
      var box = source.closest("[id$='_answers']");

      choose.classList.toggle("-on", chosen);
      choose.classList.toggle("-busy", !!box && box.classList.contains("-saving"));
      choose.setAttribute("aria-pressed", chosen ? "true" : "false");
      choose.disabled = source.disabled;
      choose.querySelector("span").textContent =
        choose.getAttribute(chosen ? "data-chosen-text" : "data-choose-text");

      // Where several answers are allowed: how many are chosen so far.
      var note = dialog.querySelector(".js-answer-view-note");
      var count = box && box.querySelector(".dt-answers-count span");
      if (note) {
        note.hidden = !count;
        note.textContent = count ? count.textContent : "";
      }
    },

    // The answers behind are drawn again after every choice: read the state again.
    watch: function(dialog) {
      var view = App.PollAnswerView;
      if (view.observer) {
        view.observer.disconnect();
      }
      view.observer = null;

      var source = view.sourceOf(dialog);
      var box = source && source.closest("[id$='_answers']");
      if (!box || !window.MutationObserver) {
        return;
      }

      view.observer = new MutationObserver(view.sync);
      view.observer.observe(box, {
        childList: true, subtree: true, attributes: true, attributeFilter: ["class"]
      });
    },

    onChoose: function() {
      var view = App.PollAnswerView;
      var source = view.current && view.sourceOf(view.current);

      if (source && !source.disabled) {
        source.click();
      }
    },

    onThumb: function() {
      var dialog = this.closest(".js-answer-view");
      var image = dialog && dialog.querySelector(".js-answer-view-image");
      if (!image) {
        return;
      }

      image.src = this.getAttribute("data-full");
      image.alt = this.getAttribute("data-alt") || "";

      Array.prototype.forEach.call(dialog.querySelectorAll(".js-answer-view-thumb"), function(thumb) {
        thumb.setAttribute("aria-current", "false");
      });
      this.setAttribute("aria-current", "true");
    },

    // The page behind does not scroll while a window is open; the width its scrollbar
    // took is kept, so nothing jumps.
    hold: function() {
      var view = App.PollAnswerView;
      var html = document.documentElement;
      if (view.saved) {
        return;
      }

      var gap = window.innerWidth - html.clientWidth;
      view.saved = { overflow: html.style.overflow, paddingRight: html.style.paddingRight };
      html.style.overflow = "hidden";
      if (gap > 0) {
        html.style.paddingRight = gap + "px";
      }

      window.addEventListener("resize", view.onResize);
    },

    release: function() {
      var view = App.PollAnswerView;

      if (view.observer) {
        view.observer.disconnect();
      }
      view.observer = null;

      if (!view.saved) {
        return;
      }

      window.removeEventListener("resize", view.onResize);
      document.documentElement.style.overflow = view.saved.overflow;
      document.documentElement.style.paddingRight = view.saved.paddingRight;
      view.saved = null;
    },

    reducedMotion: function() {
      return !!window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    }
  };
}).call(this);
