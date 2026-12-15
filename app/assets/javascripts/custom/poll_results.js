(function() {
  "use strict";

  // The results page of a poll (round 14, galerie/abstimmungen/ENTSCHEIDUNGEN.md).
  // "Details" at an answer opens one window for all answers and loads into it how the
  // people who chose the answer answered elsewhere and who they are
  // (polls/questions/answers/details). Free text stands as quotes, the first three in
  // view; "Alle … zeigen" brings the rest.
  App.PollResults = {
    trigger: null,
    request: null,
    pressedOn: null,
    saved: null,

    initialize: function() {
      var results = App.PollResults;
      results.destroy();

      if (!document.querySelector(".js-poll-results")) {
        return;
      }

      $(document).on("click.pollResults", ".js-result-details", results.open);
      $(document).on("click.pollResults", ".js-result-view-close", results.close);
      $(document).on("mousedown.pollResults", ".js-result-view", function(event) {
        results.pressedOn = event.target;
      });
      $(document).on("click.pollResults", ".js-result-view", results.onBackdrop);
      $(document).on("click.pollResults", ".js-result-tab", function() {
        results.select(this, false);
      });
      $(document).on("keydown.pollResults", ".js-result-tab", results.onTabKey);
      $(document).on("click.pollResults", ".js-result-quotes-more", results.toggleQuotes);
    },

    destroy: function() {
      var results = App.PollResults;
      var dialog = results.view();

      $(document).off(".pollResults");
      if (results.request) {
        results.request.abort();
      }
      results.request = null;
      results.trigger = null;
      if (dialog && dialog.open) {
        dialog.close();
      }
      results.release();
    },

    view: function() {
      return document.querySelector(".js-result-view");
    },

    open: function() {
      var results = App.PollResults;
      var dialog = results.view();
      if (!dialog || !dialog.showModal) {
        return;
      }

      var body = dialog.querySelector(".js-result-view-body");
      var note = document.createElement("p");

      results.trigger = this;
      dialog.querySelector(".js-result-view-title").textContent = this.getAttribute("data-title") || "";

      note.className = "dt-result-view--note";
      note.textContent = dialog.getAttribute("data-loading") || "";
      body.innerHTML = "";
      body.appendChild(note);

      if (!dialog.resultViewBound) {
        dialog.resultViewBound = true;
        dialog.addEventListener("close", results.onClose);
      }

      results.hold();
      if (!dialog.open) {
        dialog.showModal();
      }

      if (results.request) {
        results.request.abort();
      }

      var request = $.ajax({ url: this.getAttribute("data-url"), dataType: "html" });
      results.request = request;

      request.done(function(html) {
        if (results.request !== request) {
          return;
        }
        body.innerHTML = html;
        body.scrollTop = 0;
      }).fail(function(xhr, status) {
        if (results.request === request && status !== "abort") {
          note.textContent = dialog.getAttribute("data-failed") || "";
        }
      }).always(function() {
        if (results.request === request) {
          results.request = null;
        }
      });
    },

    close: function() {
      var dialog = App.PollResults.view();
      if (dialog && dialog.open) {
        dialog.close();
      }
    },

    // Fires for Esc, for × and for a click beside the window alike.
    onClose: function() {
      var results = App.PollResults;
      var trigger = results.trigger;

      if (results.request) {
        results.request.abort();
      }
      results.request = null;
      results.trigger = null;
      results.release();

      if (trigger && document.body.contains(trigger)) {
        trigger.focus({ preventScroll: true });
      }
    },

    // A click on the dimmed page closes; one that began inside the window (marking
    // text and letting go outside) does not.
    onBackdrop: function(event) {
      var results = App.PollResults;
      var pressedOn = results.pressedOn;
      results.pressedOn = null;

      if (event.target === this && (pressedOn === null || pressedOn === this)) {
        results.close();
      }
    },

    // The two tabs of the window: the chosen one shows its panel, the other hides it.
    select: function(tab, focus) {
      var list = tab.closest("[role='tablist']");
      if (!list) {
        return;
      }

      Array.prototype.forEach.call(list.querySelectorAll("[role='tab']"), function(other) {
        var on = other === tab;
        var panel = document.getElementById(other.getAttribute("aria-controls"));

        other.setAttribute("aria-selected", on ? "true" : "false");
        other.tabIndex = on ? 0 : -1;
        if (panel) {
          panel.hidden = !on;
        }
      });

      if (focus) {
        tab.focus();
      }
    },

    onTabKey: function(event) {
      var list = this.closest("[role='tablist']");
      if (!list || (event.key !== "ArrowLeft" && event.key !== "ArrowRight")) {
        return;
      }

      var tabs = Array.prototype.slice.call(list.querySelectorAll("[role='tab']"));
      var step = event.key === "ArrowLeft" ? -1 : 1;
      var next = tabs[(tabs.indexOf(this) + step + tabs.length) % tabs.length];

      event.preventDefault();
      App.PollResults.select(next, true);
    },

    toggleQuotes: function() {
      var box = this.closest(".js-result-quotes");
      var open = this.getAttribute("aria-expanded") !== "true";
      if (!box) {
        return;
      }

      Array.prototype.forEach.call(box.querySelectorAll(".dt-result-quote"), function(quote, index) {
        quote.hidden = !open && index >= 3;
      });

      this.setAttribute("aria-expanded", open ? "true" : "false");
      this.textContent = this.getAttribute(open ? "data-less" : "data-more");
    },

    // The page behind does not scroll while the window is open; the width its
    // scrollbar took is kept, so nothing jumps.
    hold: function() {
      var results = App.PollResults;
      var html = document.documentElement;
      if (results.saved) {
        return;
      }

      var gap = window.innerWidth - html.clientWidth;
      results.saved = { overflow: html.style.overflow, paddingRight: html.style.paddingRight };
      html.style.overflow = "hidden";
      if (gap > 0) {
        html.style.paddingRight = gap + "px";
      }
    },

    release: function() {
      var results = App.PollResults;
      if (!results.saved) {
        return;
      }

      document.documentElement.style.overflow = results.saved.overflow;
      document.documentElement.style.paddingRight = results.saved.paddingRight;
      results.saved = null;
    }
  };
}).call(this);
