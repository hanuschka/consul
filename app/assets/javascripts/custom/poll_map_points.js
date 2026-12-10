(function() {
  "use strict";

  var MAP_WAIT_INTERVAL = 50;
  var MAP_WAIT_ATTEMPTS = 200;

  // A citizen's pins on a map question. Decided in round 7 (galerie/abstimmungen/
  // ENTSCHEIDUNGEN.md): how many are still free stands above the map, the pins carry
  // numbers, and below the map they are listed with "Entfernen". A click on the map
  // sets a pin; a click on a pin shows its line in the list. Whether it saved is said
  // at the question (App.PollFeedback), a pin that could not be set right under the map.
  App.PollMapPoints = {
    initialize: function() {
      document.querySelectorAll(".js-poll-map-points").forEach(function(wrapper) {
        App.PollMapPoints.setup(wrapper);
      });
    },

    setup: function(wrapper) {
      var container = wrapper.querySelector("[data-map]");
      if (!container) return;

      var instance = App.PollMapPoints.mapInstanceFor(container);
      if (!instance || instance.pollMapPointsBound) return;

      instance.pollMapPointsBound = true;

      App.PollMapPoints.whenMapReady(instance, function(map) {
        App.PollMapPoints.start(wrapper, container, map);
      });
    },

    start: function(wrapper, container, map) {
      var state = {
        wrapper: wrapper,
        map: map,
        renderer: container.classList.contains("mapbox") ? App.PollMapPoints.mapbox : App.PollMapPoints.leaflet,
        maxMapPoints: parseInt(wrapper.dataset.maxMapPoints, 10) || 1,
        canPlace: wrapper.dataset.canPlaceMapPoints === "true",
        features: App.PollMapPoints.parseFeatures(wrapper.dataset.mapPoints),
        busy: false
      };

      state.renderer.create(state);

      App.PollMapPoints.render(state);

      if (!state.canPlace) return;

      state.renderer.bindMapClick(state, function(latitude, longitude) {
        App.PollMapPoints.place(state, latitude, longitude);
      });
    },

    mapInstanceFor: function(container) {
      var maps = (App.Map && App.Map.maps) || [];

      return maps.filter(function(instance) {
        return instance.element === container;
      })[0];
    },

    // Leaflet builds its map in the constructor; Mapbox only after its scripts
    // have loaded, so the instance can be registered before it has a map.
    whenMapReady: function(instance, callback) {
      if (instance.map) {
        callback(instance.map);
        return;
      }

      var attempts = 0;

      var timer = setInterval(function() {
        attempts += 1;

        var registered = ((App.Map && App.Map.maps) || []).indexOf(instance) !== -1;

        if (!registered || attempts >= MAP_WAIT_ATTEMPTS) {
          clearInterval(timer);
        } else if (instance.map) {
          clearInterval(timer);
          callback(instance.map);
        }
      }, MAP_WAIT_INTERVAL);
    },

    pinHTML: function(number) {
      return '<span class="dt-map-pin--num">' + number + "</span>";
    },

    leaflet: {
      create: function(state) {
        state.layer = L.layerGroup().addTo(state.map);
        state.pins = [];
      },

      clear: function(state) {
        state.layer.clearLayers();
        state.pins = [];
      },

      addMarker: function(state, latitude, longitude, number, label, onClick) {
        var marker = L.marker([latitude, longitude], {
          icon: L.divIcon({
            className: "dt-map-pin",
            iconSize: [30, 30],
            iconAnchor: [15, 15],
            html: App.PollMapPoints.pinHTML(number)
          }),
          keyboard: false,
          title: label,
          alt: label
        });

        if (onClick) {
          marker.on("click", function(event) {
            L.DomEvent.stopPropagation(event);
            onClick();
          });
        }

        marker.addTo(state.layer);
        state.pins.push(marker);
      },

      show: function(state, index) {
        var marker = state.pins[index];
        if (!marker) return null;

        state.map.panTo(marker.getLatLng());
        return marker.getElement();
      },

      bindMapClick: function(state, callback) {
        state.map.on("click", function(event) {
          callback(event.latlng.lat, event.latlng.lng);
        });
      }
    },

    mapbox: {
      create: function(state) {
        state.pins = [];
      },

      clear: function(state) {
        state.pins.forEach(function(marker) {
          marker.remove();
        });

        state.pins = [];
      },

      addMarker: function(state, latitude, longitude, number, label, onClick) {
        var element = document.createElement("div");
        element.className = "dt-map-pin";
        element.innerHTML = App.PollMapPoints.pinHTML(number);
        element.setAttribute("role", "img");
        element.setAttribute("aria-label", label);
        element.setAttribute("title", label);

        if (onClick) {
          element.addEventListener("click", function(event) {
            event.stopPropagation();
            onClick();
          });
        }

        var marker = new mapboxgl.Marker({
          element: element,
          anchor: "center"
        }).setLngLat([longitude, latitude]).addTo(state.map);

        state.pins.push(marker);
      },

      show: function(state, index) {
        var marker = state.pins[index];
        if (!marker) return null;

        state.map.panTo(marker.getLngLat());
        return marker.getElement();
      },

      bindMapClick: function(state, callback) {
        state.map.on("click", function(event) {
          callback(event.lngLat.lat, event.lngLat.lng);
        });
      }
    },

    parseFeatures: function(value) {
      try {
        return JSON.parse(value || "[]");
      } catch (error) {
        return [];
      }
    },

    pinLabel: function(state, number) {
      return (state.wrapper.dataset.pinText || "%{n}").replace("%{n}", number);
    },

    render: function(state) {
      state.renderer.clear(state);

      state.features.forEach(function(feature, index) {
        var coordinates = feature.geometry && feature.geometry.coordinates;
        if (!coordinates) return;

        var onClick = state.canPlace ? function() {
          App.PollMapPoints.highlight(state, index);
        } : null;

        state.renderer.addMarker(state, coordinates[1], coordinates[0], index + 1,
                                 App.PollMapPoints.pinLabel(state, index + 1), onClick);
      });

      App.PollMapPoints.updateCounter(state);
      App.PollMapPoints.renderList(state);
      App.PollMapPoints.updateAnsweredState(state);
    },

    // The pins set, under the map: the number and name show the pin, "Entfernen"
    // takes it away.
    renderList: function(state) {
      var list = state.wrapper.querySelector(".js-poll-map-points-list");
      if (!list) return;

      var data = state.wrapper.dataset;
      list.textContent = "";
      list.hidden = state.features.length === 0;

      state.features.forEach(function(feature, index) {
        var label = App.PollMapPoints.pinLabel(state, index + 1);
        var item = document.createElement("li");
        item.className = "dt-map-pins--item";

        var show = document.createElement("button");
        show.type = "button";
        show.className = "dt-map-pins--show";
        show.setAttribute("aria-label", label + ": " + (data.showText || ""));
        show.title = data.showText || "";
        show.innerHTML = App.PollMapPoints.pinHTML(index + 1);
        show.addEventListener("click", function() {
          App.PollMapPoints.showPin(state, index);
        });

        var remove = document.createElement("button");
        remove.type = "button";
        remove.className = "dt-map-pins--remove";
        remove.innerHTML = '<span aria-hidden="true">&times;</span>';
        remove.title = data.removeText || "";
        remove.setAttribute("aria-label", label + ": " + (data.removeText || ""));
        remove.addEventListener("click", function() {
          App.PollMapPoints.remove(state, feature.properties && feature.properties.id, index);
        });

        item.appendChild(show);
        item.appendChild(remove);
        list.appendChild(item);
      });
    },

    showPin: function(state, index) {
      var element = state.renderer.show(state, index);
      if (!element) return;

      element.classList.remove("-pulse");
      void element.offsetWidth;
      element.classList.add("-pulse");
    },

    // A click on a pin: its line in the list lights up and takes the keyboard.
    highlight: function(state, index) {
      var items = state.wrapper.querySelectorAll(".dt-map-pins--item");
      var item = items[index];
      if (!item) return;

      items.forEach(function(other) { other.classList.remove("-active"); });
      item.classList.add("-active");
      item.querySelector(".dt-map-pins--show").focus({ preventScroll: true });
      if (item.getBoundingClientRect().bottom > window.innerHeight) {
        item.scrollIntoView({ block: "nearest" });
      }

      clearTimeout(state.highlightTimer);
      state.highlightTimer = setTimeout(function() { item.classList.remove("-active"); }, 1800);
    },

    updateAnsweredState: function(state) {
      state.wrapper.classList.toggle("js-question-answered", state.features.length > 0);

      if (document.querySelector(".js-question-wizard") && App.QuestionWizard) {
        App.QuestionWizard.mandatoryQuestionActions();
      }
    },

    // "Noch 2 von 3 Pins frei", with a dot per pin; the same bar as the points.
    updateCounter: function(state) {
      var counter = state.wrapper.querySelector(".js-poll-map-points-counter");
      if (!counter) return;

      clearTimeout(state.fullTimer);
      counter.classList.remove("-hint");
      counter.style.height = "";

      var data = state.wrapper.dataset;
      var max = state.maxMapPoints;
      var free = Math.max(max - state.features.length, 0);
      var text = free === 0 ?
        (data.budgetFull || "").replace("%{max}", max) :
        (data.budgetHtml || "").replace("%{free}", free).replace("%{max}", max);

      var pips = "";
      if (max <= 10) {
        for (var i = 0; i < max; i++) {
          pips += i >= max - free ? '<i class="-free"></i>' : "<i></i>";
        }
        pips = '<span class="dt-points-budget--pips" aria-hidden="true">' + pips + "</span>";
      }

      counter.innerHTML = "<span>" + text + "</span>" + pips;
    },

    // Round 10 (2B): a tap into a full map is answered by the counter above it, not by
    // a red box. It shakes once, its dots pop, and for three seconds it says what to
    // do. The full sentence is read out to screen readers only.
    showFull: function(state) {
      var counter = state.wrapper.querySelector(".js-poll-map-points-counter");
      var status = state.wrapper.querySelector(".js-poll-map-points-status");

      if (status) {
        status.classList.remove("-error");
        status.textContent = state.wrapper.dataset.limitReachedText || "";
      }

      if (!counter) return;

      var text = counter.querySelector("span");
      if (!counter.classList.contains("-hint")) counter.style.height = counter.offsetHeight + "px";
      counter.classList.add("-hint");
      if (text) {
        text.textContent = (state.wrapper.dataset.budgetFullHint || "").replace("%{max}", state.maxMapPoints);
      }

      var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      if (counter.animate && !reduce) {
        counter.animate([
          { transform: "none" },
          { transform: "translateX(-5px)" },
          { transform: "translateX(5px)" },
          { transform: "translateX(-3px)" },
          { transform: "none" }
        ], { duration: 320, easing: "ease-out" });

        counter.querySelectorAll(".dt-points-budget--pips i").forEach(function(pip, index) {
          pip.animate([
            { transform: "scale(1)" },
            { transform: "scale(1.35)" },
            { transform: "scale(1)" }
          ], { duration: 320, delay: index * 60 });
        });
      }

      clearTimeout(state.fullTimer);
      state.fullTimer = setTimeout(function() {
        App.PollMapPoints.updateCounter(state);
        if (status && !status.classList.contains("-error")) status.textContent = "";
      }, 3200);
    },

    setStatus: function(state, message) {
      var status = state.wrapper.querySelector(".js-poll-map-points-status");
      if (!status) return;

      status.textContent = message || "";
      status.classList.toggle("-error", !!message);
    },

    place: function(state, latitude, longitude) {
      if (state.busy) return;

      if (state.features.length >= state.maxMapPoints) {
        App.PollMapPoints.showFull(state);
        return;
      }

      App.PollMapPoints.request(state, state.wrapper.dataset.addMapPointUrl, "POST", {
        latitude: latitude,
        longitude: longitude
      });
    },

    remove: function(state, mapPointId, index) {
      if (!mapPointId || state.busy) return;

      var button = state.wrapper.querySelectorAll(".dt-map-pins--remove")[index];
      if (button) button.classList.add("-busy");

      App.PollMapPoints.request(state, state.wrapper.dataset.removeMapPointUrl, "DELETE", {
        map_point_id: mapPointId
      });
    },

    answersId: function(state) {
      var box = state.wrapper.closest("[id$='_answers']");
      return box ? box.id : null;
    },

    request: function(state, url, method, payload) {
      var token = document.querySelector("meta[name=csrf-token]");

      state.busy = true;
      state.wrapper.classList.add("-saving");
      App.PollMapPoints.setStatus(state, "");

      var done = function() {
        state.busy = false;
        state.wrapper.classList.remove("-saving");
        state.wrapper.querySelectorAll(".-busy").forEach(function(button) {
          button.classList.remove("-busy");
        });
      };

      fetch(url, {
        method: method,
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json",
          "Accept": "application/json",
          "X-CSRF-Token": token ? token.getAttribute("content") : ""
        },
        body: JSON.stringify(payload)
      }).then(function(response) {
        return response.json().then(function(body) {
          return { ok: response.ok, body: body };
        });
      }).then(function(result) {
        done();

        if (!result.ok) {
          if (result.body && result.body.error === "limit_reached") {
            App.PollMapPoints.showFull(state);
          } else {
            App.PollMapPoints.setStatus(state, App.PollMapPoints.errorMessage(state, result.body));
          }
          return;
        }

        state.features = (result.body.features && result.body.features.features) || [];
        App.PollMapPoints.render(state);

        if (App.PollFeedback) App.PollFeedback.flash(App.PollMapPoints.answersId(state));
      }).catch(function() {
        done();
        App.PollMapPoints.setStatus(state, state.wrapper.dataset.errorText);
      });
    },

    errorMessage: function(state, body) {
      var data = state.wrapper.dataset;

      switch (body && body.error) {
        case "outside_boundary":
          return data.outsideBoundaryText;
        case "limit_reached":
          return data.limitReachedText;
        default:
          return data.errorText;
      }
    }
  };
}).call(this);
