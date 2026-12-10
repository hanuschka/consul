(function() {
  "use strict";

  App.LoaderSpinner = {
    SHOW_CLASS: "show-loader",

    initialize() {
      this.keepPhaseHeight(document.getElementById("footer-content"));
    },

    show(container) {
      $(container).addClass(this.SHOW_CLASS);
    },

    hide(container) {
      $(container).removeClass(this.SHOW_CLASS);
    },

    // While the opened phase of a project page loads anew, its content gives way to the
    // spinner. The block keeps the height it had, so the page does not shrink under the
    // visitor and jump, whatever started the loading: sorting, the search, a filter, a link of
    // the sidebar (as the phase tabs did on their own, CON-3560). The answer
    // (footer_tab.js.erb) brings the new content and gives the height free again.
    keepPhaseHeight(block) {
      if (!block || block.dataset.keepsHeight || !window.ResizeObserver) {
        return;
      }

      var showClass = this.SHOW_CLASS;
      var height = block.offsetHeight;
      var loading = block.classList.contains(showClass);

      block.dataset.keepsHeight = "true";

      new ResizeObserver(function() {
        if (!block.classList.contains(showClass)) {
          height = block.offsetHeight;
        }
      }).observe(block);

      new MutationObserver(function() {
        var nowLoading = block.classList.contains(showClass);

        if (nowLoading === loading) {
          return;
        }

        loading = nowLoading;

        if (loading) {
          if (!block.style.minHeight) {
            block.style.minHeight = height + "px";
          }
        } else {
          block.style.minHeight = "";
        }
      }).observe(block, { attributes: true, attributeFilter: ["class"] });
    }
  };
}).call(this);
