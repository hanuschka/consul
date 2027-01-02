(function() {
  "use strict";

  // Keeps the page at the phase while pictures and maps above it still load. Not every browser
  // holds the position by itself (Safari has no scroll anchoring).
  App.HashScroll = {
    TARGET_IDS: ["projekt-footer", "filter-subnav"],
    SETTLE_DELAY: 200,
    MAX_DURATION: 5000,
    INTERRUPTS: ["wheel", "touchmove", "pointerdown", "keydown"],

    initialize() {
      if (this.stopTracking) this.stopTracking();

      const id = window.location.hash.slice(1);

      if (!this.TARGET_IDS.includes(id)) return;

      const target = document.getElementById(id);

      if (!target) return;

      this.pin(target);
      this.trackLayoutShifts(target);
    },

    pin(target) {
      target.scrollIntoView({ block: "start", inline: "nearest" });
    },

    // Until everything has loaded, or until the visitor moves the page or leaves it.
    trackLayoutShifts(target) {
      const observer = new ResizeObserver(() => this.pin(target));
      const stop = () => {
        observer.disconnect();
        this.INTERRUPTS.forEach((name) => window.removeEventListener(name, stop));
        document.removeEventListener("turbolinks:before-visit", stop);
        if (this.stopTracking === stop) this.stopTracking = null;
      };

      this.stopTracking = stop;
      this.INTERRUPTS.forEach((name) => window.addEventListener(name, stop, { passive: true }));
      document.addEventListener("turbolinks:before-visit", stop);
      observer.observe(document.body);

      this.contentLoaded().then(() => window.setTimeout(stop, this.SETTLE_DELAY));
    },

    // A Turbolinks visit fires no "load" event: there the pictures themselves tell.
    contentLoaded() {
      if (document.readyState !== "complete") {
        return new Promise((resolve) => window.addEventListener("load", resolve, { once: true }));
      }

      const pending = Array.from(document.images)
        .filter((image) => !image.complete && image.loading !== "lazy")
        .map((image) => new Promise((resolve) => {
          image.addEventListener("load", resolve, { once: true });
          image.addEventListener("error", resolve, { once: true });
        }));
      const timeout = new Promise((resolve) => window.setTimeout(resolve, this.MAX_DURATION));

      return Promise.race([Promise.all(pending), timeout]);
    }
  };
}).call(this);
