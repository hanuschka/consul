(function() {
  "use strict";

  // The result of a budget on the projekt page (Budgets::Results::ListComponent, the winners as
  // cards decided 05.12.2026). The server draws everything; this script adds three things. When
  // the result opens, the votes on the cards count up while their bars grow. Pointing at a
  // winner, or reaching it with the keyboard, shows its piece in the bar of the money, as
  // pointing at a piece shows its card. Both are decoration: the numbers stand in the page, and
  // whoever has asked their device for less motion sees them at once. And the switch beside
  // the title turns the cards into the list with the count of the budget and back.
  App.BudgetResults = {
    COUNT_TIME: 800,
    COUNT_WAIT: 350,
    STEP: 110,

    initialize: function() {
      this.count();

      if (this.bound) {
        return;
      }

      this.bound = true;

      // A result can come into the page after it has loaded.
      $(document).on("ajax:complete", () => this.count());

      $(document).on("pointerover focusin", ".js-budget-results", (event) => {
        this.point(event.currentTarget, event.target.closest("[data-piece]"));
      });

      $(document).on("pointerleave focusout", ".js-budget-results", (event) => {
        this.point(event.currentTarget, null);
      });

      $(document).on("click", ".js-budget-results-view", (event) => this.switchView(event.currentTarget));
    },

    // The cards or the list with the count of the budget. A cookie keeps the choice, so the
    // server draws the same view next time.
    switchView: function(button) {
      const results = button.closest(".js-budget-results");
      const list = results.classList.toggle("-as-list");
      const label = list ? button.dataset.labelToTile : button.dataset.labelToList;

      button.setAttribute("aria-label", label);
      button.setAttribute("title", label);
      button.querySelectorAll("[data-view-mode]").forEach((half) => {
        half.classList.toggle("-in-use", (half.dataset.viewMode === "list") === list);
      });

      document.cookie = button.dataset.cookie + "=" + (list ? "list" : "cards") +
        "; path=/; max-age=31536000; SameSite=Lax";
    },

    point: function(results, target) {
      results.querySelectorAll(".-on").forEach((element) => element.classList.remove("-on"));
      results.classList.toggle("-pointing", !!target);

      if (target) {
        results.querySelectorAll('[data-piece="' + target.dataset.piece + '"]')
          .forEach((element) => element.classList.add("-on"));
      }
    },

    count: function() {
      const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

      document.querySelectorAll(".js-budget-results .js-count-up:not([data-counted])").forEach((number) => {
        number.dataset.counted = "true";

        const goal = parseInt(number.dataset.count, 10);

        if (still || !goal) {
          return;
        }

        // The card of a later winner rises later; its number starts with it.
        const card = number.closest("[data-piece]");
        const step = card ? parseInt(getComputedStyle(card).getPropertyValue("--i"), 10) || 0 : 0;
        const start = performance.now() + this.COUNT_WAIT + step * this.STEP;

        // The words after the number stay where they are while it counts.
        number.style.minWidth = String(goal).length + "ch";
        number.textContent = "0";

        const tick = (now) => {
          const part = Math.min(Math.max((now - start) / this.COUNT_TIME, 0), 1);

          number.textContent = Math.round(goal * (1 - Math.pow(1 - part, 3)));

          if (part < 1 && number.isConnected) {
            window.requestAnimationFrame(tick);
          } else {
            number.textContent = goal;
          }
        };

        window.requestAnimationFrame(tick);
      });
    }
  };
}).call(this);
