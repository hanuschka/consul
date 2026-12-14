(function() {
  "use strict";

  // The filters of Sidebar::FilterBoxComponent: every choice reloads the list. The element
  // with data-identifier names the query param and holds every input of one filter.
  // On a list page the list is exchanged without a page load (App.ListRefresh).
  // Inside a phase tab of a project page the box names two addresses (data-remote-url,
  // data-push-url): there only the tab is reloaded and the address bar follows.
  App.SidebarFilterComponent = {

    // Remembers the control that reloads the list, so that the keyboard continues there
    // afterwards (restoreCheckboxFocus).
    rememberFocus: function(control) {
      try {
        if (control && control.id) {
          window.sessionStorage.setItem("sidebarCheckboxFilterFocus", control.id);
        }
      } catch (e) {}
    },

    restoreCheckboxFocus: function() {
      try {
        var focusId = window.sessionStorage.getItem("sidebarCheckboxFilterFocus");
        window.sessionStorage.removeItem("sidebarCheckboxFilterFocus");

        if (!focusId) {
          return;
        }

        var element = document.getElementById(focusId);
        if (element && element.matches(".js-sidebar-checkbox-filter, .filter-box input")) {
          App.SidebarFilterComponent.focusControl(element);
        }
      } catch (e) {}
    },

    // A group without a choice comes back closed: it opens again for the control the
    // keyboard returns to.
    focusControl: function(element, options) {
      var group = element.closest("details");

      if (group) {
        group.open = true;
      }

      element.focus(options);
    },

    // Reloads the list after one choice. change(url) edits the query of an address.
    // options.hard: a full page load instead of a Turbolinks visit, on a page without
    // a list to exchange.
    // options.keepFocus === false: the keyboard does not return to the control.
    visit: function(control, change, options) {
      var $box = $(control).closest(".filter-box--groups");
      var remote = $box.attr("data-remote-url");
      var url = new URL(remote ? $box.attr("data-push-url") : window.location.href, window.location.origin);

      options = options || {};
      change(url);
      url.searchParams.delete("page");

      // A joined value keeps its commas readable in the address bar.
      var address = url.toString().replace(/%2C/g, ",");

      if (remote) {
        var remoteUrl = new URL(remote, window.location.origin);

        change(remoteUrl);
        remoteUrl.searchParams.delete("page");
        App.SidebarFilterComponent.reloadTab(remoteUrl.toString(), address, control.id);
        return;
      }

      if (App.ListRefresh.list()) {
        App.ListRefresh.visit(address, { control: control, keepFocus: options.keepFocus });
        return;
      }

      if (options.keepFocus !== false) {
        App.SidebarFilterComponent.rememberFocus(control);
      }

      if (options.hard) {
        window.location.href = address;
      } else {
        Turbolinks.visit(address);
      }
    },

    // Phase tab of a project page: the server answers with the new tab, the address bar
    // gets the address of the whole page, the page stays where it is scrolled to and the
    // keyboard returns to the control.
    reloadTab: function(remoteUrl, address, focusId) {
      var url = new URL(remoteUrl, window.location.origin);

      url.searchParams.set("keep_scroll", "true");
      $("#footer-content").addClass("show-loader");

      App.Ajax.request({ method: "GET", url: url.toString(), dataType: "script" }).always(function() {
        var target = (focusId && document.getElementById(focusId)) ||
          document.querySelector("#footer-content .filter-box summary");

        if (target) {
          App.SidebarFilterComponent.focusControl(target, { preventScroll: true });
        }
      });

      App.RemoteLinksPushState.pushState(address);
    },

    // Dot list (Sidebar::RadioFilterComponent) and the two-part switch: the row with
    // data-all-value removes the param, every other row sets it. data-clear names further
    // params a choice removes.
    applyRadio: function(radio) {
      var $list = $(radio).closest("[data-identifier]");
      var identifier = $list.attr("data-identifier");
      var removes = radio.value === $list.attr("data-all-value");
      var clear = ($list.attr("data-clear") || "").split(",");

      $list.find("li.label-selected").removeClass("label-selected");
      $(radio).closest("li").addClass("label-selected");

      App.SidebarFilterComponent.visit(radio, function(url) {
        if (removes) {
          url.searchParams.delete(identifier);
        } else {
          url.searchParams.set(identifier, radio.value);
        }

        clear.forEach(function(param) {
          if (param) {
            url.searchParams.delete(param);
          }
        });
      });
    },

    // The last row of a dot list (extra_label) reloads nothing: it opens the fields below it.
    reveal: function(radio) {
      $(radio).closest("[data-identifier]").find("li.label-selected").removeClass("label-selected");
      $(radio).closest("li").addClass("label-selected");
      document.getElementById(radio.getAttribute("aria-controls")).hidden = false;
    },

    // Tick list and chips: identifier[]=1&identifier[]=2, or with data-join one joined
    // value (identifier=1,2). With data-single a new choice replaces the old one.
    applyCheckbox: function(checkbox) {
      var $checkbox = $(checkbox);
      var $list = $checkbox.closest("[data-identifier]");
      var identifier = $list.attr("data-identifier");
      var join = $list.attr("data-join");
      var keepFocus = checkbox.dataset.skipFocusRestore !== "true";

      if ($list.attr("data-single") && checkbox.checked) {
        $list.find("input:checked").not(checkbox).prop("checked", false);
      }

      var values = $list.find("input:checked").map(function() {
        return $(this).val();
      }).get();

      delete checkbox.dataset.skipFocusRestore;
      $checkbox.closest("li").toggleClass("selected-option", $checkbox.is(":checked"));

      App.SidebarFilterComponent.visit(checkbox, function(url) {
        url.searchParams.delete(identifier);
        url.searchParams.delete(identifier + "[]");

        if (join && values.length) {
          url.searchParams.set(identifier, values.join(join));
        } else if (!join) {
          values.forEach(function(value) {
            url.searchParams.append(identifier + "[]", value);
          });
        }
      }, { hard: true, keepFocus: keepFocus });
    },

    initialize: function() {
      App.SidebarFilterComponent.restoreCheckboxFocus();

      $("body").on("change", ".js-sidebar-radio-filter", function() {
        App.SidebarFilterComponent.applyRadio(this);
      });

      $("body").on("change", ".js-sidebar-radio-reveal", function() {
        App.SidebarFilterComponent.reveal(this);
      });

      $("body").on("change", ".js-sidebar-checkbox-filter", function() {
        App.SidebarFilterComponent.applyCheckbox(this);
      });

      $("body").on("click", ".filter-box--reset[data-remote-url]", function(event) {
        event.preventDefault();
        App.SidebarFilterComponent.reloadTab(this.getAttribute("data-remote-url"), this.getAttribute("data-push-url"));
      });
    }

  };
}).call(this);
