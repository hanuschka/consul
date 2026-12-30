(function() {
  "use strict";

  // A list page shows another selection (filter box, sorting, search, pages of the list)
  // without a page load: the address is fetched in the background and only the list, its
  // pager, the side column and the pins of the map are exchanged. The page stays where it
  // is scrolled to, the address bar and the Back button follow.
  // Whatever is unexpected (another page answers, a part is missing) ends in a page load.
  var STATUS_ID = "list-refresh-status";
  var BUSY_CLASS = "-refreshing";
  var LIST_START_GAP = 16;
  var MAP_WAIT_STEP = 100;
  var MAP_WAIT_STEPS = 50;

  // Set by the scripts of a map while it runs, never by the server.
  var RUNTIME_MAP_DATA = [
    "data-initialized",
    "data-keyboard-focus-observed",
    "data-gesture-handling-touch-content",
    "data-gesture-handling-scroll-content"
  ];

  // What can take the keyboard in the head of a list (toolbar, head of a table).
  var HEAD_CONTROLS = "a[href], button, input:not([type='hidden']), select, summary";
  var DROPDOWNS = ".js-resources-list dropdown-select-menu, .js-list-head dropdown-select-menu";

  App.ListRefresh = {
    initialized: false,
    request: null,
    path: null,

    initialize: function() {
      // The page the list on screen belongs to: a step back to another page loads it.
      this.path = window.location.pathname;

      if (this.initialized) {
        return;
      }

      $(document).on("click",
        ".js-resources-list a[href], .js-list-head a[href], .pagination a[href], .filter-box a[href]",
        this.followLink.bind(this));
      $(document).on("submit",
        ".js-resources-list form.js-text-search-form, .js-list-head form.js-text-search-form",
        this.followSearch.bind(this));

      // Before Turbolinks, which would load the whole page for a step back.
      window.addEventListener("popstate", this.followHistory.bind(this), true);

      this.initialized = true;
    },

    // The one list of a list page. Lists inside a phase tab of a project page reload
    // their tab instead (App.SidebarFilterComponent.reloadTab), and a list whose toolbar
    // asks an address of its own (activity of a user) reloads itself.
    list: function(root) {
      var lists = (root || document).querySelectorAll("main .js-resources-list");

      if (lists.length !== 1 || lists[0].closest("#footer-content") ||
          (root || document).querySelector("main .js-list-head [data-remote]")) {
        return null;
      }

      return lists[0];
    },

    // The head of the list where it stands on its own, above the map and the columns
    // (Resources::List::ToolbarComponent). A head inside the list comes anew with the list.
    head: function(root) {
      return Array.prototype.filter.call((root || document).querySelectorAll("main .js-list-head"), function(head) {
        return !head.closest(".js-resources-list");
      })[0] || null;
    },

    row: function(list) {
      return list.closest(".flex-layout");
    },

    sidebar: function(row) {
      return row && row.querySelector(":scope > .sidebar");
    },

    // The pager follows the list or the element that wraps the list.
    pager: function(list) {
      return [list.nextElementSibling, list.parentElement.nextElementSibling].filter(function(element) {
        return element && element.matches(".pagination-centered");
      })[0] || null;
    },

    followLink: function(event) {
      var link = event.currentTarget;
      var list = this.list();

      if (!list || event.isDefaultPrevented() || event.button > 0 ||
          event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) {
        return;
      }

      if (link.target === "_blank" || link.hasAttribute("data-remote") || link.hasAttribute("data-method") ||
          link.hasAttribute("download") || link.getAttribute("href").charAt(0) === "#") {
        return;
      }

      var url = new URL(link.href, window.location.href);

      if (url.origin !== window.location.origin || url.pathname !== window.location.pathname) {
        return;
      }

      var row = this.row(list);
      var pager = this.pager(list);
      var head = this.head();
      var filterBox = link.closest(".filter-box");
      var inPager = !!pager && pager.contains(link);
      var inBody = !!link.closest(".js-resources-list--body");
      var inHead = !!head && head.contains(link);

      if (!list.contains(link) && !inPager && !inHead && !(filterBox && row && row.contains(filterBox))) {
        return;
      }

      event.preventDefault();

      // A step to another page of the list, or a choice made in the middle of the list,
      // continues at the start of the list. Everything else stays where it is.
      this.visit(url.toString(), { control: link, toListStart: inPager || inBody });
    },

    followSearch: function(event) {
      var form = event.currentTarget;
      var input = form.querySelector("input[name='search']");

      if (!this.list() || !input || event.isDefaultPrevented() || form.hasAttribute("data-remote")) {
        return;
      }

      var target = new URL(form.getAttribute("action") || window.location.pathname, window.location.href);

      if (target.origin !== window.location.origin || target.pathname !== window.location.pathname) {
        return;
      }

      // The address on screen is the selection in use, the search term joins it.
      var url = new URL(window.location.href);

      if (input.value.trim()) {
        url.searchParams.set("search", input.value);
      } else {
        url.searchParams.delete("search");
      }

      url.searchParams.delete("page");
      url.hash = "";
      event.preventDefault();

      this.visit(url.toString(), { control: input });
    },

    // Turbolinks keeps the address the page was loaded with and files its copy of the page
    // under it when the visitor leaves. It learns the address the list shows now, so the copy
    // of a filtered list is not shown later for the list without filters.
    followTurbolinks: function() {
      var controller = window.Turbolinks && Turbolinks.controller;
      var current = controller && controller.location;

      if (!current || typeof current.constructor.wrap !== "function") {
        return;
      }

      controller.location = controller.lastRenderedLocation = current.constructor.wrap(window.location.href);
    },

    followHistory: function(event) {
      if (!event.state || !event.state.listRefresh) {
        return;
      }

      if (this.list() && this.path === window.location.pathname) {
        event.stopImmediatePropagation();
        this.followTurbolinks();
        this.visit(window.location.href, { push: false, keepFocus: false });
      } else if (!event.state.turbolinks) {
        Turbolinks.visit(window.location.href, { action: "replace" });
      }
    },

    // options.control: the control that asked, it stays where it is on screen.
    // options.toListStart: continue at the start of the list instead.
    // options.keepFocus === false: the keyboard does not return to a control.
    // options.push === false: the address bar already shows the address (step back).
    visit: function(address, options) {
      var self = this;
      var list = this.list();

      options = options || {};

      if (!list) {
        Turbolinks.visit(address);
        return;
      }

      if (this.request) {
        this.request.abort();
      }

      var request = this.request = new AbortController();

      options.anchor = this.mark(options.control);

      if (options.push !== false) {
        // The entry the list was opened with is marked too: a step back to it stays in place.
        if (!window.history.state || !window.history.state.listRefresh) {
          window.history.replaceState($.extend({}, window.history.state, { listRefresh: true }), "",
            window.location.href);
        }

        window.history.pushState({ listRefresh: true }, "", address);
        this.followTurbolinks();
      }

      list.classList.add(BUSY_CLASS);
      list.setAttribute("aria-busy", "true");

      window.fetch(address, { credentials: "same-origin", headers: { Accept: "text/html" }, signal: request.signal })
        .then(function(response) {
          if (!response.ok || new URL(response.url).pathname !== new URL(address, window.location.href).pathname) {
            throw new Error("list refresh: unexpected answer");
          }

          return response.text();
        })
        .then(function(html) {
          if (self.request !== request) {
            return;
          }

          self.request = null;

          if (!self.swap(new DOMParser().parseFromString(html, "text/html"), options)) {
            throw new Error("list refresh: page does not match");
          }
        })
        .catch(function(error) {
          // A newer choice took over: its answer decides.
          if (error.name === "AbortError" || self.request && self.request !== request) {
            return;
          }

          self.request = null;
          window.location.replace(address);
        });
    },

    swap: function(fresh, options) {
      var list = this.list();
      var freshList = this.list(fresh);

      if (!list || !freshList) {
        return false;
      }

      var row = this.row(list);
      var freshRow = this.row(freshList);
      var sidebar = this.sidebar(row);
      var freshSidebar = this.sidebar(freshRow);

      if (!row || !freshRow || !sidebar !== !freshSidebar) {
        return false;
      }

      var head = this.head();
      var freshHead = this.head(fresh);

      if (!head !== !freshHead) {
        return false;
      }

      var maps = this.pairMaps(row, fresh, freshRow);

      if (!maps) {
        return false;
      }

      var pager = this.pager(list);
      var focus = options.keepFocus === false ? null :
        this.mark(document.activeElement, [list, pager, sidebar, head]);
      var anchor = this.place(options.anchor);
      var anchorTop = anchor ? anchor.getBoundingClientRect().top : null;

      var newPager = this.swapPager(list, pager, freshList);
      var newList = document.importNode(freshList, true);
      var newHead = head ? document.importNode(freshHead, true) : null;

      list.replaceWith(newList);

      if (head) {
        head.replaceWith(newHead);
      }

      if (sidebar) {
        this.swapSidebar(sidebar, freshSidebar);
      }

      document.title = fresh.title || document.title;

      this.revive([newHead, newList, newPager, sidebar]);

      maps.forEach(function(pair) {
        this.redrawMap(pair, this.row(newList));
      }, this);

      if (options.toListStart) {
        this.showListStart(newList);
      } else {
        this.returnTo(focus, options.anchor, anchorTop);
      }

      this.announce(newList);

      return true;
    },

    swapPager: function(list, pager, freshList) {
      var freshPager = this.pager(freshList);

      if (!freshPager) {
        if (pager) {
          pager.remove();
        }

        return null;
      }

      var newPager = document.importNode(freshPager, true);

      if (pager) {
        pager.replaceWith(newPager);
      } else if (freshPager.previousElementSibling === freshList) {
        list.after(newPager);
      } else {
        list.parentElement.after(newPager);
      }

      return newPager;
    },

    // The cards of the side column come anew. What the visitor opened or closed stays so:
    // the cards on a phone and the groups of the filter box.
    swapSidebar: function(sidebar, freshSidebar) {
      var imported = document.importNode(freshSidebar, true);

      this.carryOver(sidebar, imported, ".sidebar-card > .sidebar-card--content", function(old, fresh) {
        fresh.style.display = old.style.display;
      });

      this.carryOver(sidebar, imported, ".filter-box details", function(old, fresh) {
        fresh.open = old.open;
      });

      sidebar.replaceChildren.apply(sidebar, Array.prototype.slice.call(imported.childNodes));
    },

    carryOver: function(from, to, selector, carry) {
      var old = from.querySelectorAll(selector);
      var fresh = to.querySelectorAll(selector);

      if (old.length !== fresh.length) {
        return;
      }

      old.forEach(function(element, index) {
        carry(element, fresh[index]);
      });
    },

    // What the scripts of the page set up once per page load, for the parts that came anew.
    revive: function(parts) {
      parts.forEach(function(part) {
        if (part) {
          $(part).foundation();
        }
      });

      document.querySelectorAll(".js-resources-list .js-text-search-form, .js-list-head .js-text-search-form")
        .forEach(function(form) {
          App.TextSearchFormComponent.initializeFor(form);
        });

      App.SidebarCardComponent.updateTitlesInteractivity();
      App.Projekts.toggleProjektsInSidebarFilter();
      App.CollapseTextComponent.enableHoverButtons();
      App.Studio.SiteContentBlockEditor.initialize();
      // Last: the head shows what the filter box of the new selection holds.
      App.ListToolbar.refresh();
    },

    // The controls of a head that stands on its own, then those in the head of the list.
    headControls: function() {
      var list = this.list();
      var head = this.head();
      var controls = head ? Array.prototype.slice.call(head.querySelectorAll(HEAD_CONTROLS)) : [];

      return list ? controls.concat(Array.prototype.filter.call(list.querySelectorAll(HEAD_CONTROLS), function(control) {
        return !control.closest(".js-resources-list--body");
      })) : [];
    },

    // How to find an element again after the exchange: by its id, the toggle of a
    // dropdown by its place among the dropdowns, anything else of the filter box by the
    // head of the box, a chip of the side column by the code it names (sustainable
    // development goals), a control in the head of the list by its place among them.
    // Only elements inside one of the given parts, if parts are given.
    mark: function(element, parts) {
      if (!element || element === document.body || !element.isConnected) {
        return null;
      }

      if (parts && !parts.some(function(part) { return part && part.contains(element); })) {
        return null;
      }

      var mark = {};

      if (element.id) {
        mark.id = element.id;

        if (element.matches("input[type='text'], input[type='search']")) {
          mark.value = element.value;
          mark.selection = [element.selectionStart, element.selectionEnd];
        }
      } else if (element.closest("dropdown-select-menu")) {
        mark.dropdown = Array.prototype.indexOf.call(
          document.querySelectorAll(DROPDOWNS),
          element.closest("dropdown-select-menu")
        );
      } else if (element.closest(".filter-box")) {
        mark.filterBox = true;
      } else if (element.hasAttribute("data-code") && element.closest("main .sidebar")) {
        mark.code = element.getAttribute("data-code");
      } else {
        mark.head = this.headControls().indexOf(element);

        if (mark.head === -1) {
          return null;
        }
      }

      return mark;
    },

    find: function(mark) {
      if (!mark) {
        return null;
      }

      if (mark.id) {
        return document.getElementById(mark.id);
      }

      if (mark.filterBox) {
        return document.querySelector(".filter-box .filter-box--reset, .filter-box summary");
      }

      if (mark.code) {
        return Array.prototype.filter.call(document.querySelectorAll("main .sidebar [data-code]"), function(chip) {
          return chip.getAttribute("data-code") === mark.code;
        })[0] || null;
      }

      if (mark.head !== undefined) {
        return this.headControls()[mark.head] || null;
      }

      var dropdown = document.querySelectorAll(DROPDOWNS)[mark.dropdown];

      return dropdown ? dropdown.querySelector(".js-dropdown-select-menu-toggle") : null;
    },

    // Where a control stands on screen. A control of the filter box without an id is
    // measured by the box: the reset link in its head comes and goes with the choices.
    place: function(mark) {
      return mark && mark.filterBox ? document.querySelector(".filter-box") : this.find(mark);
    },

    // The keyboard continues at the control it was on, and the control that asked stands
    // where it stood: the page does not move under the pointer.
    returnTo: function(focus, anchor, anchorTop) {
      var target = this.find(focus);

      if (target) {
        if (focus.value !== undefined && target.value !== focus.value) {
          target.value = focus.value;
        }

        App.SidebarFilterComponent.focusControl(target, { preventScroll: true });

        if (focus.selection) {
          try {
            target.setSelectionRange(focus.selection[0], focus.selection[1]);
          } catch (e) {}
        }
      }

      var again = this.place(anchor);

      if (again && anchorTop !== null) {
        var moved = again.getBoundingClientRect().top - anchorTop;

        if (Math.abs(moved) > 1) {
          window.scrollBy(0, moved);
        }
      }
    },

    // Below the menu, and below the bar of a head on its own that stays in view.
    showListStart: function(list) {
      var header = document.querySelector(".js-sticky-header");
      var head = this.head();
      var top = list.getBoundingClientRect().top + window.pageYOffset -
        (header ? header.offsetHeight : 0) - (head ? App.ListToolbar.stuckHeight(head) : 0) - LIST_START_GAP;
      var calm = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

      window.scrollTo({ top: Math.max(top, 0), behavior: calm ? "auto" : "smooth" });

      list.setAttribute("tabindex", "-1");
      list.focus({ preventScroll: true });
    },

    // Says to a screen reader that the list changed, the page did not load anew.
    announce: function(list) {
      var label = list.getAttribute("data-refreshed-label");

      if (!label) {
        return;
      }

      var status = document.getElementById(STATUS_ID);

      if (!status) {
        status = document.createElement("div");
        status.id = STATUS_ID;
        status.className = "show-for-sr";
        status.setAttribute("role", "status");
        document.body.appendChild(status);
      }

      // An empty list says what its empty state says (data-list-refresh-empty), not a zero.
      var empty = list.querySelector("[data-list-refresh-empty]");
      var message = empty && empty.getAttribute("data-list-refresh-empty") || this.countMessage(list, label);

      status.textContent = "";

      window.setTimeout(function() {
        status.textContent = message;
      }, 50);
    },

    // The number of all hits as the head of the list writes it ("2 von 6 Beiträgen"), else
    // the entries on this page. The head is already the fresh one here.
    countMessage: function(list, label) {
      var head = this.head();
      var count = list.querySelector(".js-list-count") || (head && head.querySelector(".js-list-count"));
      var countLabel = list.getAttribute("data-refreshed-count-label");

      if (count && countLabel) {
        return countLabel.replace("{count}", count.textContent.trim());
      }

      return label.replace("{shown}", list.querySelectorAll(".resources-list--inner > li").length);
    },

    // The maps above the list: the general map of a list (App.Map) and the overview maps
    // of offers and municipal plans.
    mapKinds: function() {
      return [
        {
          selector: "[data-map]",
          map: function(element) {
            var instance = App.Map.maps.filter(function(candidate) {
              return candidate.element === element;
            })[0];

            return instance && instance.map;
          },
          redraw: function(element) {
            if (!$(element).is(":visible")) {
              return;
            }

            // jQuery keeps what it once read from the data attributes.
            $(element).removeData();
            App.Map.showMapDataOverlayLoading($(element).closest(".js-map-data-wrapper"));
            App.Map.destroyMapForElementId(element.id);
            App.Map.initializeMapForElementId(element.id);
          }
        },
        App.ListRefresh.overviewMapKind(".js-offers-map-container", ".js-offers-map", App.OffersMap),
        App.ListRefresh.overviewMapKind(".js-municipal-plans-map-container", ".js-municipal-plans-map",
          App.MunicipalPlansMap)
      ];
    },

    // block: the element around the map. The server leaves it out while the selection
    // has nothing to show on a map.
    overviewMapKind: function(selector, block, owner) {
      return {
        selector: selector,
        block: block,
        map: function(element) {
          var entry = owner.maps.filter(function(candidate) {
            return candidate.container === element;
          })[0];

          return entry && entry.map;
        },
        clear: function() {
          owner.destroy();
        },
        redraw: function() {
          owner.destroy();
          owner.initialize();
        }
      };
    },

    // [{ kind, element, fresh }, ...] for every map whose data changed, or null if the
    // maps of the two pages do not match. A map that goes has no fresh element, a map
    // that comes (in the block right above the row of the list) no element.
    pairMaps: function(row, fresh, freshRow) {
      var pairs = [];
      var matching = this.mapKinds().every(function(kind) {
        var outside = function(root, listRow) {
          return Array.prototype.filter.call(root.querySelectorAll("main " + kind.selector), function(element) {
            return !listRow.contains(element);
          });
        };
        var old = outside(document, row);
        var anew = outside(fresh, freshRow);

        if (kind.block && old.length === 1 && anew.length === 0 && old[0].closest(kind.block)) {
          pairs.push({ kind: kind, element: old[0], fresh: null });
          return true;
        }

        if (kind.block && old.length === 0 && anew.length === 1 &&
            freshRow.previousElementSibling === anew[0].closest(kind.block)) {
          pairs.push({ kind: kind, element: null, fresh: anew[0] });
          return true;
        }

        if (old.length !== anew.length) {
          return false;
        }

        return old.every(function(element, index) {
          var wrapped = !!element.closest(".js-map-data-wrapper");

          if (element.id !== anew[index].id || wrapped !== !!anew[index].closest(".js-map-data-wrapper")) {
            return false;
          }

          if (App.ListRefresh.mapDataChanged(element, anew[index])) {
            pairs.push({ kind: kind, element: element, fresh: anew[index] });
          }

          return true;
        });
      });

      return matching ? pairs : null;
    },

    mapData: function(element) {
      return Array.prototype.filter.call(element.attributes, function(attribute) {
        return attribute.name.indexOf("data-") === 0 && RUNTIME_MAP_DATA.indexOf(attribute.name) === -1;
      });
    },

    mapDataChanged: function(element, fresh) {
      var old = this.mapData(element);
      var anew = this.mapData(fresh);

      return old.length !== anew.length || anew.some(function(attribute) {
        return element.getAttribute(attribute.name) !== attribute.value;
      });
    },

    // The map gets the data of the new selection and is drawn again, at the place and
    // zoom the visitor left it at. A map that comes or goes does so with its block.
    redrawMap: function(pair, row) {
      var element = pair.element;
      var kind = pair.kind;

      if (!pair.fresh) {
        kind.clear();
        element.closest(kind.block).remove();
        return;
      }

      if (!element) {
        row.before(document.importNode(pair.fresh.closest(kind.block), true));
        kind.redraw();
        return;
      }

      var map = kind.map(element);
      var view = map && typeof map.getCenter === "function" && typeof map.getZoom === "function" ?
        { center: map.getCenter(), zoom: map.getZoom() } : null;

      this.mapData(element).forEach(function(attribute) {
        element.removeAttribute(attribute.name);
      });

      this.mapData(pair.fresh).forEach(function(attribute) {
        element.setAttribute(attribute.name, attribute.value);
      });

      // A map the visitor hid is drawn anew when it is shown again (App.ListToolbar).
      if (element.closest(".js-list-map-panel[hidden]")) {
        element.listMapStale = true;
        return;
      }

      kind.redraw(element);

      if (view) {
        this.whenMapDrawn(kind, element, MAP_WAIT_STEPS, function(drawn) {
          if (typeof drawn.jumpTo === "function") {
            drawn.jumpTo(view);
          } else if (typeof drawn.setView === "function") {
            drawn.setView(view.center, view.zoom, { animate: false });
          }
        });
      }
    },

    // A Mapbox map is only there once its library has loaded.
    whenMapDrawn: function(kind, element, steps, callback) {
      var map = kind.map(element);

      if (map) {
        callback(map);
      } else if (steps > 0) {
        window.setTimeout(function() {
          App.ListRefresh.whenMapDrawn(kind, element, steps - 1, callback);
        }, MAP_WAIT_STEP);
      }
    }
  };
}).call(this);
