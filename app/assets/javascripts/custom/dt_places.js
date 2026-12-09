(function() {
  "use strict";

  // A phase with places in the new design (ProjektPointOfInterestPins::ListComponent and
  // CategoryFilterComponent, decided 09.12.2026, galerie/ort-von-interesse).
  // A row of the list opens the popup of its place on the map, and the row of the place
  // whose popup is open is marked. On a wide screen the list floats over the left of the
  // map: the open place is moved clear of it. The thumbs of a row rate the place the way the
  // popup does; row, popup and the badges on the marker show the same counts.
  // The category buttons are links that reload the tab: the space bar presses them too, and
  // the focus returns to the button that was pressed.
  // The script reads the map through what App.Map keeps of it (maps, clusterGroup, the id
  // of a marker) and opens a popup with the click the marker listens to. Without the script
  // the list is a plain list.
  var ROOT = ".js-dt-places";
  var ROW = ".js-dt-place";
  var RATING = ".js-dt-place-rating";
  var PIN = "projekt_point_of_interest_pin";

  App.DtPlaces = {
    root: function(node) {
      return node && node.closest ? node.closest(ROOT) : null;
    },

    instance: function(root) {
      return (App.Map && App.Map.maps || []).filter(function(instance) {
        return instance.element && root.contains(instance.element);
      })[0];
    },

    row: function(root, id) {
      return root.querySelector(ROW + "[data-pin-id='" + parseInt(id, 10) + "']");
    },

    isPin: function(layer) {
      return !!(layer && layer.options && layer.options.resource_type === PIN);
    },

    layer: function(instance, id) {
      var group = instance && instance.clusterGroup;

      if (!group || !group.getLayers) {
        return null;
      }

      return group.getLayers().filter(function(layer) {
        return App.DtPlaces.isPin(layer) && parseInt(layer.options.id, 10) === parseInt(id, 10);
      })[0] || null;
    },

    // The place whose popup, or whose card at the bottom of a narrow map, is open.
    openLayer: function(map) {
      var popup = map._popup;

      if (map._dtPopupDock && map._dtPopupDock.layer) {
        return map._dtPopupDock.layer;
      }

      return popup && popup._source && map.hasLayer(popup) ? popup._source : null;
    },

    // Marks the row of the open place and no other. A row behind "Weitere Orte zeigen"
    // comes into the open.
    sync: function(root) {
      var instance = App.DtPlaces.instance(root);
      var layer = instance && instance.map ? App.DtPlaces.openLayer(instance.map) : null;
      var current = App.DtPlaces.isPin(layer) ? App.DtPlaces.row(root, layer.options.id) : null;
      var fold = current ? current.closest("details") : null;

      Array.prototype.forEach.call(root.querySelectorAll(ROW + ".-current"), function(row) {
        if (row !== current) {
          row.classList.remove("-current");
          row.removeAttribute("aria-current");
        }
      });

      if (current) {
        current.classList.add("-current");
        current.setAttribute("aria-current", "true");

        if (fold && !fold.open) {
          fold.open = true;
        }
      }
    },

    // On a wide screen the list floats over the left of the map: how many pixels of the
    // map it covers. Nothing where the list stands below the map.
    cover: function(root) {
      var instance = App.DtPlaces.instance(root);
      var list = root.querySelector(".dt-places--list");

      if (!instance || !list || getComputedStyle(list).position === "static") {
        return 0;
      }

      return Math.max(Math.round(list.getBoundingClientRect().right -
                                 instance.element.getBoundingClientRect().left), 0);
    },

    // The open place and its popup stay clear of the list that floats over the map.
    makeRoom: function(root) {
      var instance = App.DtPlaces.instance(root);
      var map = instance && instance.map;
      var layer = map ? App.DtPlaces.openLayer(map) : null;
      var cover = App.DtPlaces.cover(root);
      var point, least;

      if (!cover || !layer || !layer.getLatLng || map._dtPopupDock) {
        return;
      }

      point = map.latLngToContainerPoint(layer.getLatLng());
      // Half of the popup card and a margin beside the list.
      least = cover + 164;

      if (point.x < least) {
        map.panBy([point.x - least, 0], { animate: !App.DtPlaces.reducedMotion() });
      }
    },

    // ---------- The list, shown on request ----------
    // The popups of the map tell about a place already: the list stays away until the
    // visitor asks for it (Tobias, 09.12.2026), and then stays for the rest of the visit,
    // through every reload of the tab. A list that says there are no places is always shown.

    listWanted: function() {
      try {
        return window.sessionStorage.getItem("dtPlacesList") === "1";
      } catch (error) {
        return !!App.DtPlaces.wanted;
      }
    },

    rememberList: function(open) {
      App.DtPlaces.wanted = open;

      try {
        window.sessionStorage.setItem("dtPlacesList", open ? "1" : "0");
      } catch (error) {
        // A browser without storage keeps the wish until the page is left.
      }
    },

    listButton: function(root) {
      return root.parentElement ? root.parentElement.querySelector(".js-dt-places-toggle") : null;
    },

    setList: function(root, open) {
      var button = App.DtPlaces.listButton(root);
      var text = button ? button.querySelector(".js-dt-places-toggle-text") : null;

      root.classList.toggle("-list-open", open);

      if (button) {
        button.setAttribute("aria-expanded", open ? "true" : "false");
      }

      if (text) {
        text.textContent = button.getAttribute(open ? "data-hide" : "data-show");
      }
    },

    restoreList: function(root) {
      App.DtPlaces.setList(root, App.DtPlaces.listWanted());
    },

    // The map moves by half of what the list covers: what stood in the middle of the map
    // stands in the middle of what is left of it.
    toggleList: function(button) {
      var places = App.DtPlaces;
      var frame = button.closest(".projekt-footer--inner");
      var root = frame ? frame.querySelector(ROOT) : null;
      var instance, open, covered;

      if (!root) {
        return;
      }

      open = !root.classList.contains("-list-open");
      covered = places.cover(root);
      places.setList(root, open);
      places.rememberList(open);
      places.measure(root);
      covered = open ? places.cover(root) : covered;
      instance = places.instance(root);

      if (covered && instance && instance.map && instance.map.panBy) {
        instance.map.panBy([(open ? -1 : 1) * covered / 2, 0], { animate: !places.reducedMotion() });
      }

      // A text that was not shown has no height: where it ends is measured now.
      if (open && App.DtVoices && App.DtVoices.refresh) {
        App.DtVoices.refresh();
      }
    },

    // ---------- The larger view of the map ----------
    // The map becomes a sheet above the blurred page; the category buttons and the list
    // stand in it (footer_phases/point_of_interest.scss).

    larger: function(root) {
      return root.querySelector(".map_location.expanded");
    },

    // The list starts below the buttons, however many rows they take.
    measure: function(root) {
      var frame = root.parentElement;
      var bar = frame && frame.querySelector(".projekt-point-of-interest-toolbar");

      if (bar) {
        frame.style.setProperty("--place-filter-height", bar.offsetHeight + "px");
      }
    },

    collapse: function(root) {
      var instance = App.DtPlaces.instance(root);

      if (instance && instance.collapseMap && App.DtPlaces.larger(root)) {
        instance.collapseMap();
      }
    },

    // A category button reloads the tab, and with it the map: the page stays blurred
    // meanwhile and the new map opens in the larger view again, without its movement.
    hold: function(root) {
      App.DtPlaces.keepLarger = !!(root && App.DtPlaces.larger(root));

      if (App.DtPlaces.keepLarger) {
        document.documentElement.classList.add("dt-places-hold");
        window.setTimeout(App.DtPlaces.release, 8000);
      }
    },

    release: function() {
      document.documentElement.classList.remove("dt-places-hold");
    },

    resume: function(root, instance) {
      if (!App.DtPlaces.keepLarger) {
        return;
      }

      App.DtPlaces.keepLarger = false;

      if (instance.expandMap) {
        root.classList.add("-still");
        instance.expandMap();
        window.setTimeout(function() { root.classList.remove("-still"); }, 400);
      }

      App.DtPlaces.release();
    },

    // The map tells when a popup opens or closes; the card at the bottom of a narrow map
    // and the larger view only change a class of the map.
    watch: function(root) {
      var instance = App.DtPlaces.instance(root);
      var map = instance && instance.map;
      var later = function() {
        window.setTimeout(function() {
          App.DtPlaces.measure(root);
          App.DtPlaces.sync(root);
        }, 0);
      };
      var cover;

      if (!map || !map.on || map._dtPlacesWatched) {
        return !!map;
      }

      map._dtPlacesWatched = true;
      map.on("popupopen popupclose", later);
      map.on("popupopen", function() {
        window.setTimeout(function() { App.DtPlaces.makeRoom(root); }, 320);
      });

      // The middle of the view the map starts with moves into the part the list leaves free.
      cover = App.DtPlaces.cover(root);

      if (cover && map.panBy) {
        map.panBy([-cover / 2, 0], { animate: false });
      }

      App.DtPlaces.resume(root, instance);

      if (window.MutationObserver) {
        new MutationObserver(later).observe(instance.element, { attributes: true, attributeFilter: ["class"] });
      }

      later();

      return true;
    },

    // The maps are drawn after the page and again after each reload of the tab.
    watchAll: function(tries) {
      var pending = false;

      Array.prototype.forEach.call(document.querySelectorAll(ROOT), function(root) {
        App.DtPlaces.restoreList(root);

        if (!App.DtPlaces.watch(root)) {
          pending = true;
        }
      });

      if (pending && tries > 0) {
        window.setTimeout(function() { App.DtPlaces.watchAll(tries - 1); }, 250);
      }
    },

    reducedMotion: function() {
      return window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    },

    // On a phone the map stands above the list: it comes into view first.
    reveal: function(element) {
      var styles = getComputedStyle(document.body);
      var top = (parseFloat(styles.getPropertyValue("--dt-menu-height")) || 0) +
        (parseFloat(styles.getPropertyValue("--dt-admin-bar-height")) || 0) + 12;
      var box = element.getBoundingClientRect();

      if (box.top >= top && box.bottom <= window.innerHeight) {
        return;
      }

      window.scrollTo({
        top: window.pageYOffset + box.top - top,
        behavior: App.DtPlaces.reducedMotion() ? "auto" : "smooth"
      });
    },

    isOpen: function(map, layer) {
      return App.DtPlaces.openLayer(map) === layer;
    },

    show: function(button) {
      var places = App.DtPlaces;
      var root = places.root(button);
      var row = button.closest(ROW);
      var instance = root && places.instance(root);
      var layer, open;

      if (!instance || !instance.map) {
        return;
      }

      places.watch(root);
      places.reveal(instance.element);
      layer = places.layer(instance, row.getAttribute("data-pin-id"));

      // A map that loads its places on demand has none yet.
      if (!layer) {
        return;
      }

      open = function() {
        if (!places.isOpen(instance.map, layer)) {
          layer.fire("click");
        }
      };

      if (instance.clusterGroup.zoomToShowLayer && instance.clusterGroup.hasLayer(layer)) {
        instance.clusterGroup.zoomToShowLayer(layer, open);
      } else {
        open();
      }
    },

    close: function(button) {
      var root = App.DtPlaces.root(button);
      var instance = root && App.DtPlaces.instance(root);

      if (instance && instance.map && App.DtPlaces.openLayer(instance.map) && App.MapPopupCard) {
        App.MapPopupCard.close(instance.map);
      }
    },

    // ---------- Rating ----------

    labels: function(group) {
      var list = group.closest(".js-dt-places-list");

      try {
        return JSON.parse(list.getAttribute("data-rating-labels")) || {};
      } catch (error) {
        return {};
      }
    },

    // Draws the thumbs of a row from the state the server sent.
    draw: function(group, rating) {
      var labels = App.DtPlaces.labels(group);

      if (rating.mine !== undefined) {
        group.setAttribute("data-mine", rating.mine || "");
      }

      Array.prototype.forEach.call(group.querySelectorAll(".js-dt-place-vote"), function(button) {
        var side = button.getAttribute("data-side");
        var count = parseInt(rating[side], 10) || 0;
        var pressed = group.getAttribute("data-mine") === side;
        var icon = button.querySelector("i");

        button.querySelector(".js-dt-place-count").textContent = count;
        button.setAttribute("aria-label", (labels[side] || "") + ": " + count);
        button.setAttribute("aria-pressed", pressed ? "true" : "false");
        button.classList.toggle("-active", pressed);

        if (icon) {
          icon.classList.toggle("fas", pressed);
          icon.classList.toggle("far", !pressed);
        }
      });
    },

    say: function(group, text) {
      var status = group.querySelector(".js-dt-place-status");

      if (status) {
        status.textContent = text || "";
      }
    },

    // Why the visitor cannot rate, or that the click did not get through, below the thumbs.
    explain: function(group, html) {
      var row = group.closest(ROW);
      var note = row.querySelector(".js-dt-place-reason");

      if (!note) {
        note = document.createElement("p");
        note.className = "dt-place--reason js-dt-place-reason";
        note.setAttribute("role", "status");
        group.parentNode.insertBefore(note, group.nextSibling);
      }

      // The reason comes rendered and sanitised from the server; it may hold links.
      note.innerHTML = html;
    },

    forget: function(group) {
      var note = group.closest(ROW).querySelector(".js-dt-place-reason");

      if (note) {
        note.parentNode.removeChild(note);
      }
    },

    escape: function(text) {
      var holder = document.createElement("span");

      holder.textContent = text || "";

      return holder.innerHTML;
    },

    vote: function(button) {
      var places = App.DtPlaces;
      var group = button.closest(RATING);
      var row = group.closest(ROW);
      var side = button.getAttribute("data-side");
      var undo = group.getAttribute("data-mine") === side;
      var labels = places.labels(group);
      var reason;

      if (group.classList.contains("-busy")) {
        return;
      }

      if (group.getAttribute("data-can-rate") !== "true") {
        reason = group.closest(".js-dt-places-list").querySelector(".js-dt-places-reason");
        places.explain(group, reason ? reason.innerHTML : places.escape(labels.failed));
        return;
      }

      group.classList.add("-busy");
      places.forget(group);

      $.ajax(group.getAttribute("data-url"), {
        type: undo ? "DELETE" : "POST",
        dataType: "json",
        contentType: "application/json",
        data: undo ? null : JSON.stringify({ value: side })
      }).done(function(rating) {
        places.draw(group, rating);
        places.say(group, button.getAttribute("aria-label"));
        places.own = true;
        App.PinRating.announceChange(row.getAttribute("data-pin-id"), { up: rating.up, down: rating.down || 0 });
        places.own = false;
        places.refreshPopup(row);
      }).fail(function(request) {
        var rating = request.responseJSON;

        if (rating && rating.up !== undefined) {
          places.draw(group, rating);
        }

        places.explain(group, (rating && !rating.can_rate && rating.reason_html) || places.escape(labels.failed));
      }).always(function() {
        group.classList.remove("-busy");
      });
    },

    // The popup of the same place redraws its thumbs; the focus stays in the row.
    refreshPopup: function(row) {
      var url = row.getAttribute("data-refresh-url");
      var holders = Array.prototype.filter.call(document.querySelectorAll("[data-map-popup-vote]"), function(holder) {
        try {
          return JSON.parse(holder.getAttribute("data-state")).refresh_url === url;
        } catch (error) {
          return false;
        }
      });

      if (!holders.length || !App.MapPopupVote) {
        return;
      }

      $.ajax(url, { type: "GET", dataType: "json", cache: false }).done(function(data) {
        var vote = data.card && data.card.vote;

        holders.forEach(function(holder) {
          var wrapper = document.createElement("div");

          if (vote && holder.parentNode) {
            wrapper.innerHTML = App.MapPopupVote.html(vote);
            holder.parentNode.replaceChild(wrapper.firstChild, holder);
          }
        });
      });
    },

    // Somebody rated in the popup: the row takes the counts at once and asks for the rest.
    onChanged: function(detail) {
      var places = App.DtPlaces;

      if (places.own || !detail) {
        return;
      }

      Array.prototype.forEach.call(document.querySelectorAll(ROW + "[data-pin-id='" + parseInt(detail.id, 10) + "']"), function(row) {
        var group = row.querySelector(RATING);

        if (!group) {
          return;
        }

        places.draw(group, { up: detail.up, down: detail.down });

        $.ajax(row.getAttribute("data-refresh-url"), { type: "GET", dataType: "json", cache: false }).done(function(data) {
          if (data.rating) {
            places.draw(group, { up: data.rating.up, down: data.rating.down, mine: data.rating.mine || "" });
          }
        });
      });
    },

    // ---------- Category buttons ----------

    // The tab is replaced as a whole: once the pressed button has left the page, its
    // successor takes the focus and the new number of places is said.
    afterReload: function(link) {
      var key = link.getAttribute("data-chip");
      var tries = 80;
      var timer = window.setInterval(function() {
        var next, heading, status;

        tries -= 1;

        if (document.body.contains(link) && tries > 0) {
          return;
        }

        window.clearInterval(timer);

        if (document.body.contains(link)) {
          return;
        }

        next = document.querySelector(".js-dt-places-chip[data-chip='" + key + "']");
        heading = document.querySelector(".dt-places-list--heading, .dt-places-list .list-empty--title");
        status = document.querySelector(".js-dt-places-status");

        if (next && (!document.activeElement || document.activeElement === document.body)) {
          next.focus({ preventScroll: true });
        }

        if (heading && status) {
          status.textContent = heading.textContent.trim();
        }

        App.DtPlaces.watchAll(20);
      }, 100);
    }
  };

  $(document).on("click", ROOT + " .js-dt-place-show", function() {
    App.DtPlaces.show(this);
  });

  $(document).on("keydown", ROOT + " .js-dt-place-show", function(event) {
    if (event.key === "Escape") {
      App.DtPlaces.close(this);
    }
  });

  $(document).on("click", ROOT + " .js-dt-place-vote", function(event) {
    event.preventDefault();
    App.DtPlaces.vote(this);
  });

  $(document).on("click", ".js-dt-places-chip", function() {
    var frame = this.closest(".projekt-footer--inner");

    $(this).closest(".js-dt-places-filter").addClass("-loading");
    App.DtPlaces.hold(frame && frame.querySelector(ROOT));
    App.DtPlaces.afterReload(this);
  });

  $(document).on("click", ".js-dt-places-toggle", function() {
    App.DtPlaces.toggleList(this);
  });

  // A click beside the sheet closes the larger view: the blurred page is drawn by the
  // block of the map, so that click arrives there.
  document.addEventListener("click", function(event) {
    var block = event.target;

    if (block.classList && block.classList.contains("dt-places--map")) {
      App.DtPlaces.collapse(block.closest(ROOT));
    }
  });

  // Who leaves the larger view with the keyboard closes it: the focus never sits on
  // something the sheet covers.
  document.addEventListener("focusin", function(event) {
    Array.prototype.forEach.call(document.querySelectorAll(ROOT), function(root) {
      if (App.DtPlaces.larger(root) && !root.parentElement.contains(event.target)) {
        App.DtPlaces.collapse(root);
      }
    });
  });

  window.addEventListener("resize", function() {
    Array.prototype.forEach.call(document.querySelectorAll(ROOT), App.DtPlaces.measure);
  });

  $(document).on("keydown", ".js-dt-places-chip", function(event) {
    if (event.key === " " || event.key === "Spacebar") {
      event.preventDefault();
      this.click();
    }
  });

  // Before a click on the map reaches its marker, the map is listened to.
  $(document).on("pointerdown focusin", ROOT, function() {
    App.DtPlaces.watch(this);
  });

  document.addEventListener("pin-rating:changed", function(event) {
    App.DtPlaces.onChanged(event.detail);
  });

  // A text in a closed block has no height: where it ends is measured once the block is
  // open ("Weiterlesen", custom/dt_voices.js). "toggle" does not bubble.
  document.addEventListener("toggle", function(event) {
    var block = event.target;

    if (block.classList && block.classList.contains("js-dt-places-more") && block.open) {
      App.DtVoices.refresh();
    }
  }, true);

  $(document).on("turbolinks:load", function() {
    App.DtPlaces.watchAll(20);
  });
}).call(this);
