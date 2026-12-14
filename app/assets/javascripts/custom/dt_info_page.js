(function() {
  "use strict";

  // A page of the administration without a project (Pages::InfoPageComponent): the print
  // button, the table of contents that opens on a phone and closes again after a jump, and
  // the mark on the section that is read right now.
  App.DtInfoPage = {
    // A section counts as read once its heading is above this line (below the sticky head).
    READ_LINE: 140,
    frame: null,

    initialize: function() {
      $(document).off(".dtInfoPage");
      $(window).off(".dtInfoPage");

      $(document).on("click.dtInfoPage", ".js-info-page-print", function() {
        window.print();
      });
      $(document).on("click.dtInfoPage", ".js-info-page-toc-toggle", App.DtInfoPage.onToggle);
      $(document).on("click.dtInfoPage", ".js-info-page-toc-link", App.DtInfoPage.onJump);

      if (document.querySelector(".js-info-page-toc")) {
        $(window).on("scroll.dtInfoPage resize.dtInfoPage", App.DtInfoPage.schedule);
        App.DtInfoPage.mark();
      }
    },

    destroy: function() {
      $(document).off(".dtInfoPage");
      $(window).off(".dtInfoPage");
      if (App.DtInfoPage.frame) {
        window.cancelAnimationFrame(App.DtInfoPage.frame);
        App.DtInfoPage.frame = null;
      }
    },

    onToggle: function() {
      var toc = this.closest(".js-info-page-toc");
      var open = !toc.classList.contains("-open");

      toc.classList.toggle("-open", open);
      this.setAttribute("aria-expanded", open ? "true" : "false");
    },

    // On a phone the list closes after a jump, so the section is not hidden below it. The
    // heading takes the focus, so the keyboard and a screen reader go on from there.
    onJump: function() {
      var toc = this.closest(".js-info-page-toc");
      var target = document.getElementById(decodeURIComponent(this.hash.slice(1)));
      var toggle = toc.querySelector(".js-info-page-toc-toggle");

      if (toc.classList.contains("-open")) {
        toc.classList.remove("-open");
        toggle.setAttribute("aria-expanded", "false");
      }

      if (target) {
        target.setAttribute("tabindex", "-1");
        window.setTimeout(function() { target.focus({ preventScroll: true }); }, 0);
      }
    },

    schedule: function() {
      if (App.DtInfoPage.frame) {
        return;
      }
      App.DtInfoPage.frame = window.requestAnimationFrame(function() {
        App.DtInfoPage.frame = null;
        App.DtInfoPage.mark();
      });
    },

    mark: function() {
      var links = Array.prototype.slice.call(document.querySelectorAll(".js-info-page-toc-link"));
      var current = null;

      links.forEach(function(link) {
        var heading = document.getElementById(decodeURIComponent(link.hash.slice(1)));

        if (heading && heading.getBoundingClientRect().top <= App.DtInfoPage.READ_LINE) {
          current = link;
        }
      });

      links.forEach(function(link) {
        if (link === current) {
          link.setAttribute("aria-current", "true");
        } else {
          link.removeAttribute("aria-current");
        }
      });
    }
  };
}).call(this);
