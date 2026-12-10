(function() {
  "use strict";
  App.RemoteLinksPushState = {
    pushState: function(link) {
      history.pushState({ turbolinks: {} }, "", link)
    },

    initialize: function() {
      $("body").on("click", ".js-remote-link-push-state", function() {
        var link = $(this).data('footer-tab-back-url')
        App.RemoteLinksPushState.pushState(link);
      });

      $("body").on("click", "#footer-content ul.pagination li a[data-remote='true']", function() {
        var targetPage = new URL(event.target.href).searchParams.get('page')

        var link = new URL(window.location.href);
        link.searchParams.set('page', targetPage)

        App.RemoteLinksPushState.pushState(link);
      });

      // A search inside a phase tab: the address bar follows, as it does for a filter
      // or a page. The form names its phase in its address.
      $("body").on("submit", "#footer-content form.js-text-search-form[data-remote='true']", function() {
        var link = new URL(window.location.href);
        var term = this.querySelector("[name='search']").value.trim();
        var phaseId = new URL(this.action, window.location.origin).pathname.split("/").pop();

        if (/^\d+$/.test(phaseId)) {
          link.searchParams.set("projekt_phase_id", phaseId);
        }

        if (term) {
          link.searchParams.set("search", term);
        } else {
          link.searchParams.delete("search");
        }

        link.searchParams.delete("page");
        App.RemoteLinksPushState.pushState(link);
      });
    }
  };
}).call(this);
