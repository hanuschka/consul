(function() {
  "use strict";

  // The support button of a card (Resources::SupportComponent) and the two
  // buttons of a rating (Resources::RatingComponent). A click is
  // answered by a script that swaps the whole area (proposals/vote.js.erb,
  // ideas/vote.js.erb, deficiency_reports/vote.js.erb). This keeps the button from being sent twice, says
  // so when the request fails and, once the answer is in, puts the keyboard
  // focus back, lets the count pop, moves the quorum bar and tells screen
  // readers the new state. It
  // also opens and closes the places to share a supported entry to.
  App.SupportButton = {
    initialize: function() {
      if (this.bound) {
        return;
      }

      this.bound = true;

      $(document).on("ajax:beforeSend", ".supports.-counter form", (event) => {
        return this.sent(event.currentTarget);
      });

      $(document).on("ajax:error", ".supports.-counter form", (event) => {
        this.failed(event.currentTarget);
      });

      // Right after the click the pointer still rests on the button. It only
      // offers to withdraw once the pointer or the focus has left it.
      ["mouseout", "focusout"].forEach((type) => {
        document.addEventListener(type, (event) => {
          const button = event.target.closest ? event.target.closest(".js-support-button") : null;

          if (button && !button.contains(event.relatedTarget)) {
            button.closest(".supports").classList.remove("-settling");
          }
        });
      });

      // The share button next to a supported entry opens the places to share
      // to. A click elsewhere or Escape closes them again.
      document.addEventListener("click", (event) => {
        const toggle = event.target.closest ? event.target.closest(".js-support-share-toggle") : null;

        if (toggle) {
          this.toggleShare(toggle);
        } else if (!event.target.closest || !event.target.closest(".js-support-share")) {
          this.closeShares();
        }
      });

      document.addEventListener("keydown", (event) => {
        const open = document.querySelector(".js-support-share-toggle[aria-expanded='true']");

        if (event.key === "Escape" && open) {
          this.closeShares();
          open.focus();
        }
      });
    },

    toggleShare: function(toggle) {
      const wasOpen = toggle.getAttribute("aria-expanded") === "true";

      this.closeShares();

      if (!wasOpen) {
        toggle.setAttribute("aria-expanded", "true");
        toggle.parentElement.querySelector(".dt-support-share--panel").hidden = false;
      }
    },

    closeShares: function() {
      document.querySelectorAll(".js-support-share-toggle[aria-expanded='true']").forEach((toggle) => {
        toggle.setAttribute("aria-expanded", "false");
        toggle.parentElement.querySelector(".dt-support-share--panel").hidden = true;
      });
    },

    // What stays on the page while the answer swaps the support area: the
    // votes holder of a proposal, or the holder a card puts around the area.
    holderOf: function(form) {
      return form.closest("[id$='_votes'], .js-support-holder");
    },

    sent: function(form) {
      const button = form.querySelector(".js-support-button");
      const holder = this.holderOf(form);

      if (!button || !holder) {
        return true;
      }

      if (button.classList.contains("-busy")) {
        return false;
      }

      const note = form.closest(".supports").querySelector(".dt-support-error");

      if (note) {
        note.remove();
      }

      button.classList.add("-busy");
      button.setAttribute("aria-busy", "true");
      holder.dtSupportProgress = this.progressOf(holder);
      holder.dtSupportKey = button.dataset.supportKey || null;
      this.watch(holder, document.activeElement === button);

      return true;
    },

    // The answer replaces what the holder contains.
    watch: function(holder, focused) {
      this.unwatch(holder);

      holder.dtSupportObserver = new MutationObserver(() => {
        this.unwatch(holder);
        this.arrived(holder, focused);
      });
      holder.dtSupportObserver.observe(holder, { childList: true });
    },

    unwatch: function(holder) {
      if (holder.dtSupportObserver) {
        holder.dtSupportObserver.disconnect();
        holder.dtSupportObserver = null;
      }
    },

    arrived: function(holder, focused) {
      const area = holder.querySelector(".supports.-counter");

      if (!area) {
        return;
      }

      const button = this.buttonOf(area, holder.dtSupportKey);

      area.classList.add("-fresh", "-settling");
      window.setTimeout(() => area.classList.remove("-fresh"), 900);

      if (button && focused) {
        button.focus({ preventScroll: true });
      }

      this.grow(area, holder.dtSupportProgress);
      this.announce(area.dataset.supportLive);
    },

    // Where an area has two buttons (a rating), the one that was clicked.
    buttonOf: function(area, key) {
      const same = key ? area.querySelector(".js-support-button[data-support-key='" + key + "']") : null;

      return same || area.querySelector(".js-support-button");
    },

    // How far the quorum bar stood before the click.
    progressOf: function(holder) {
      const fill = holder.querySelector(".dt-support-quorum--fill");

      return fill ? fill.style.width : null;
    },

    // The answer brings a new bar. It starts where the old one stood and moves
    // to its place, so the support is seen to count.
    grow: function(area, from) {
      const fill = area.querySelector(".dt-support-quorum--fill");

      if (!fill || !from || from === fill.style.width) {
        return;
      }

      const to = fill.style.width;

      fill.style.transition = "none";
      fill.style.width = from;
      fill.getBoundingClientRect();
      fill.style.transition = "";
      fill.style.width = to;
    },

    failed: function(form) {
      const button = form.querySelector(".js-support-button");
      const area = form.closest(".supports");
      const holder = this.holderOf(form);

      if (holder) {
        this.unwatch(holder);
      }

      if (button) {
        button.classList.remove("-busy");
        button.removeAttribute("aria-busy");
      }

      if (area && !area.querySelector(".dt-support-error")) {
        const note = document.createElement("p");

        note.className = "dt-support-error";
        note.setAttribute("role", "alert");
        note.textContent = area.dataset.supportError;
        area.appendChild(note);
      }
    },

    announce: function(text) {
      if (!text) {
        return;
      }

      let region = document.getElementById("dt-support-live");

      if (!region) {
        region = document.createElement("div");
        region.id = "dt-support-live";
        region.setAttribute("role", "status");
        region.setAttribute("aria-live", "polite");
        region.style.cssText = "position:absolute;width:1px;height:1px;margin:-1px;overflow:hidden;" +
          "clip:rect(0 0 0 0);white-space:nowrap";
        document.body.appendChild(region);
      }

      region.textContent = "";
      window.setTimeout(() => {
        region.textContent = text;
      }, 60);
    }
  };
}).call(this);
