(function() {
  "use strict";

  // The phase bar of a project page: one line of tabs that scrolls sideways. Arrows at the edges
  // and the list of all phases appear once the tabs no longer fit.
  App.PhaseTabs = {
    initialize: function() {
      $("body").off(".phaseTabs")
        .on("click.phaseTabs", ".js-phase-tabs-arrow", App.PhaseTabs.scrollByArrow)
        .on("keydown.phaseTabs", ".js-phase-tabs [role='tab']", App.PhaseTabs.moveFocus)
        .on("click.phaseTabs", ".js-phase-tabs-all-button", App.PhaseTabs.togglePanel)
        .on("click.phaseTabs", ".js-phase-tabs-panel-link", App.PhaseTabs.openFromPanel)
        .on("keydown.phaseTabs", ".js-phase-tabs-all", App.PhaseTabs.closeOnEscape)
        .on("click.phaseTabs", App.PhaseTabs.closeOnOutsideClick);
      $(window).off("resize.phaseTabs").on("resize.phaseTabs", App.PhaseTabs.update);

      if (!App.PhaseTabs.bar()) {
        return;
      }

      App.PhaseTabs.list().addEventListener("scroll", App.PhaseTabs.update, { passive: true });
      App.PhaseTabs.sync();
    },

    bar: function() {
      return document.querySelector(".js-phase-tabs");
    },

    list: function() {
      return App.PhaseTabs.bar().querySelector(".js-phases-list");
    },

    // The tabs shown: the user view of the admin bar hides some.
    tabs: function() {
      return Array.prototype.filter.call(App.PhaseTabs.list().querySelectorAll("[role='tab']"), function(tab) {
        return tab.getClientRects().length > 0;
      });
    },

    // Brings the bar in step with the opened phase: after the page has loaded and after every
    // change of phase (footer_tab.js.erb).
    sync: function() {
      var bar = App.PhaseTabs.bar();

      if (!bar) {
        return;
      }

      var tabs = App.PhaseTabs.tabs();
      var panel = document.getElementById("footer-content");
      var selectedTab = null;

      tabs.forEach(function(tab) {
        var selected = tab.parentElement.classList.contains("is-active");

        tab.setAttribute("aria-selected", selected ? "true" : "false");
        tab.setAttribute("tabindex", selected ? "0" : "-1");

        if (selected) {
          selectedTab = tab;
        }
      });

      if (selectedTab && panel) {
        panel.setAttribute("aria-labelledby", selectedTab.id);
      } else if (tabs.length) {
        tabs[0].setAttribute("tabindex", "0");
      }

      Array.prototype.forEach.call(bar.querySelectorAll(".js-phase-tabs-panel-link"), function(link) {
        if (selectedTab && link.dataset.projektPhaseId === selectedTab.parentElement.dataset.projektPhaseId) {
          link.setAttribute("aria-current", "true");
        } else {
          link.removeAttribute("aria-current");
        }
      });

      App.PhaseTabs.update();
      App.PhaseTabs.showSelected();
      App.PhaseTabs.update();
    },

    // Scrolls the bar, not the page, until the opened phase is in view.
    showSelected: function() {
      var list = App.PhaseTabs.list();
      var selected = list.querySelector(".is-active");

      if (!selected) {
        return;
      }

      var margin = 48;
      var listBox = list.getBoundingClientRect();
      var tabBox = selected.getBoundingClientRect();

      if (tabBox.left < listBox.left + margin) {
        list.scrollLeft -= listBox.left + margin - tabBox.left;
      } else if (tabBox.right > listBox.right - margin) {
        list.scrollLeft += tabBox.right - (listBox.right - margin);
      }
    },

    update: function() {
      var bar = App.PhaseTabs.bar();

      if (!bar) {
        return;
      }

      var list = App.PhaseTabs.list();
      var track = bar.querySelector(".js-phase-tabs-track");
      var all = bar.querySelector(".js-phase-tabs-all");
      var left = bar.querySelector(".js-phase-tabs-arrow[data-direction='-1']");
      var right = bar.querySelector(".js-phase-tabs-arrow[data-direction='1']");

      all.hidden = list.scrollWidth - list.clientWidth <= 2;

      var max = list.scrollWidth - list.clientWidth;
      var atStart = list.scrollLeft <= 2;
      var atEnd = list.scrollLeft >= max - 2;

      App.PhaseTabs.toggleArrow(left, atStart, right);
      App.PhaseTabs.toggleArrow(right, atEnd, left);
      track.classList.toggle("-fade-left", !atStart);
      track.classList.toggle("-fade-right", !atEnd);
    },

    // An arrow that disappears under the focus hands the focus to the other one.
    toggleArrow: function(arrow, hide, other) {
      var focused = document.activeElement === arrow;

      arrow.hidden = hide;

      if (hide && focused) {
        other.hidden = false;
        other.focus();
      }
    },

    scrollByArrow: function() {
      var list = App.PhaseTabs.list();
      var calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      var distance = Math.max(160, list.clientWidth * 0.7) * Number(this.dataset.direction);

      list.scrollBy({ left: distance, behavior: calm ? "auto" : "smooth" });
    },

    // Arrow keys, Home and End move the focus from tab to tab. Enter opens the tab as a link
    // does, the space bar opens it too.
    moveFocus: function(event) {
      var tabs = App.PhaseTabs.tabs();
      var index = tabs.indexOf(this);
      var target = null;

      if (event.key === "ArrowRight") {
        target = tabs[(index + 1) % tabs.length];
      } else if (event.key === "ArrowLeft") {
        target = tabs[(index - 1 + tabs.length) % tabs.length];
      } else if (event.key === "Home") {
        target = tabs[0];
      } else if (event.key === "End") {
        target = tabs[tabs.length - 1];
      } else if (event.key === " ") {
        event.preventDefault();
        this.click();
        return;
      } else {
        return;
      }

      event.preventDefault();
      target.focus();
    },

    panel: function() {
      return App.PhaseTabs.bar().querySelector(".js-phase-tabs-panel");
    },

    setPanel: function(open) {
      var bar = App.PhaseTabs.bar();

      if (!bar) {
        return;
      }

      App.PhaseTabs.panel().hidden = !open;
      bar.querySelector(".js-phase-tabs-all-button").setAttribute("aria-expanded", open ? "true" : "false");
    },

    togglePanel: function() {
      App.PhaseTabs.setPanel(App.PhaseTabs.panel().hidden);
    },

    // The list of all phases opens a phase through its tab, so both ways behave alike. Without
    // the script the link loads the page with that phase.
    openFromPanel: function(event) {
      var tab = document.querySelector("#filter-subnav-" + this.dataset.projektPhaseId + " [role='tab']");

      if (!tab) {
        return;
      }

      event.preventDefault();
      App.PhaseTabs.setPanel(false);
      tab.focus({ preventScroll: true });
      tab.click();
    },

    closeOnEscape: function(event) {
      if (event.key !== "Escape" || App.PhaseTabs.panel().hidden) {
        return;
      }

      App.PhaseTabs.setPanel(false);
      App.PhaseTabs.bar().querySelector(".js-phase-tabs-all-button").focus();
    },

    closeOnOutsideClick: function(event) {
      if (!App.PhaseTabs.bar() || App.PhaseTabs.panel().hidden || event.target.closest(".js-phase-tabs-all")) {
        return;
      }

      App.PhaseTabs.setPanel(false);
    }
  };
}).call(this);
