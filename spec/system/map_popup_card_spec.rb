require "rails_helper"

describe "Popup of a marker on a map of the public site", type: :system do
  let(:popup) { ".leaflet-popup.map-popup-card" }

  def point_at(latitude, longitude)
    { "type" => "FeatureCollection", "features" => [{
      "type" => "Feature", "properties" => {},
      "geometry" => { "type" => "Point", "coordinates" => [longitude, latitude] }
    }] }
  end

  # The page scripts read the CSRF meta tag, which is only rendered with forgery protection on.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  describe "of a proposal" do
    let(:projekt_phase) do
      create(:proposal_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now).tap do |phase|
        phase.projekt.update!(activated: true)
      end
    end
    let(:proposal) { create(:proposal, projekt_phase: projekt_phase, title: "Bench <b>by the</b> river") }
    let(:support) { "#{popup} .map-popup-card--vote button[data-side='up']" }

    # The map of all proposals starts at the centre of the default map, so the pin goes there.
    before do
      default_map = MapLocation.default
      latitude = (default_map.latitude || Setting["map.latitude"]).to_f
      longitude = (default_map.longitude || Setting["map.longitude"]).to_f

      create(:map_location, mappable: proposal, latitude: latitude, longitude: longitude, zoom: 15,
                            features: point_at(latitude, longitude))
    end

    # The map moves for a moment to make room for the card. A click made meanwhile
    # lands beside its target, so the card has to lie still before a test goes on.
    def open_popup
      visit proposals_path

      find("#proposals_map .leaflet-marker-icon").click

      expect(page).to have_css("#proposals_map .map-popup-card--title")
      expect(page).not_to have_css("#proposals_map .leaflet-pan-anim")
    end

    it "is a card that links to the proposal and shows its title as typed" do
      open_popup

      within(popup) do
        expect(page).to have_css("a.map-popup-card--title[href^='/proposals/#{proposal.id}']",
                                 exact_text: "Bench <b>by the</b> river")
        expect(page).not_to have_css(".map-popup-card--title b")
        expect(page).to have_css(".map-popup-card--eyebrow", text: /#{Regexp.escape(proposal.projekt.name)}/i)
        expect(page).to have_css(".map-popup-card--footer.-shared .map-popup-card--more",
                                 text: I18n.t("custom.map.popup.more_short"))
        expect(page).not_to have_css("img")
      end
    end

    # Without an image a low band with the pattern of the tiles stands in its place.
    it "wears a low band where the image is missing" do
      open_popup

      expect(page).to have_css("#{popup} .map-popup-card--content.-with-band > .map-popup-card--media.-placeholder")
      expect(page).not_to have_css("#{popup} .map-popup-card--content.-with-image")

      band = page.evaluate_script(<<~JS)
        (function() {
          var media = document.querySelector(".leaflet-popup .map-popup-card--media.-placeholder");
          var close = document.querySelector(".leaflet-popup .leaflet-popup-close-button").getBoundingClientRect();
          var box = media.getBoundingClientRect();

          return { height: Math.round(box.height), pattern: getComputedStyle(media, "::before").content !== "none",
                   close_on_band: close.top >= box.top && close.bottom <= box.bottom };
        })()
      JS

      expect(band).to eq("height" => 52, "pattern" => true, "close_on_band" => true)
    end

    it "names its close button in the page language" do
      open_popup

      label = I18n.t("custom.map.popup.close")
      expect(page).to have_css("#{popup} .leaflet-popup-close-button[aria-label='#{label}'][title='#{label}']")
    end

    it "shows the labels and the sentiment of the proposal" do
      label = ProjektLabel.create!(projekt_phase: projekt_phase, name: "Traffic", color: "#e65100", icon: "bicycle")
      sentiment = Sentiment.create!(projekt_phase: projekt_phase, name: "Agreement", color: "#2e7d32")
      projekt_phase.settings.find_by!(key: "feature.form.labels").update!(value: "active")
      proposal.update!(projekt_labels: [label], sentiment: sentiment)

      open_popup

      within("#{popup} .map-popup-card--chips") do
        expect(page).to have_css(".map-popup-card--chip.-topic", text: "Traffic")
        expect(page).to have_css(".map-popup-card--chip.-sentiment", text: "Agreement")
      end
    end

    # The calm form of the card: the facts stand below a line, and a frame or a filled
    # ground belongs to what can be clicked only.
    it "sets the facts apart by a line, names the author without a picture " \
       "and keeps the pointer to the page and the close button plain" do
      label = ProjektLabel.create!(projekt_phase: projekt_phase, name: "Traffic", color: "#e65100", icon: "bicycle")
      projekt_phase.settings.find_by!(key: "feature.form.labels").update!(value: "active")
      proposal.update!(projekt_labels: [label])

      open_popup

      expect(page).to have_css("#{popup} .map-popup-card--author", text: proposal.author_name)
      expect(page).not_to have_css("#{popup} .map-popup-card--author :is(img, [aria-hidden])", visible: :all)

      look = page.evaluate_script(<<~JS)
        (function() {
          var popup = document.querySelector(".leaflet-popup.map-popup-card");
          var style = function(selector) { return getComputedStyle(popup.querySelector(selector)); };
          var clear = function(colour) { return colour === "rgba(0, 0, 0, 0)" || colour === "transparent"; };

          return {
            line_above_chips: style(".map-popup-card--chips").borderTopWidth,
            line_above_author: style(".map-popup-card--author").borderTopWidth,
            more_is_text: clear(style(".map-popup-card--more").backgroundColor),
            close_is_plain: clear(style(".leaflet-popup-close-button").backgroundColor)
          };
        })()
      JS

      expect(look).to eq("line_above_chips" => "1px", "line_above_author" => "0px",
                         "more_is_text" => true, "close_is_plain" => true)
    end

    it "shows the image of the proposal above the title" do
      image = proposal.build_image(user: proposal.author, title: "Bench")
      image.attachment.attach(io: file_fixture("clippy.jpg").open, filename: "clippy.jpg")
      image.save!(validate: false)

      open_popup

      expect(page).to have_css("#{popup}.-with-image img.map-popup-card--image[alt='']", visible: :all)
    end

    it "supports the proposal from the card and takes the support back" do
      user = create(:user, :verified)
      login_as(user)
      open_popup

      expect(page).to have_css("#{support}[aria-pressed='false']")

      find(support).click

      expect(page).to have_css("#{support}[aria-pressed='true']")
      expect(user.voted_up_for?(proposal.reload)).to be true

      find(support).click

      expect(page).to have_css("#{support}[aria-pressed='false']")
      expect(Vote.where(voter: user).count).to eq 0
    end

    it "tells a visitor over the card why supporting is not possible, and goes back to the card" do
      open_popup

      find(support).click

      within("#{popup} .map-popup-card--layer") do
        expect(page).to have_css("a[href*='#{new_user_session_path}']")
      end
      expect(page.evaluate_script("document.activeElement.className")).to eq "map-popup-card--layer"

      find("#{popup} .map-popup-card--layer-back").click

      expect(page).not_to have_css(".map-popup-card--layer")
      expect(page).to have_css("#{popup} a.map-popup-card--title")
      expect(Vote.count).to eq 0
    end

    it "opens the sign-in window from the card of a pin on the map" do
      open_popup
      find(support).click
      within("#{popup} .map-popup-card--layer") { find("a[href*='#{new_user_session_path}']").click }

      expect(page).to have_css("dialog#auth-window[open]")
      expect(page).to have_current_path(proposals_path)
    end

    it "closes when its marker is clicked a second time" do
      open_popup
      expect(page).to have_css(popup)

      find("#proposals_map .leaflet-marker-icon").click

      expect(page).not_to have_css(popup)
    end

    context "on a narrow map" do
      before { page.driver.browser.manage.window.resize_to(390, 844) }

      after { page.driver.browser.manage.window.resize_to(1280, 1024) }

      it "lies as a sheet at the bottom of the map instead of covering it" do
        open_popup

        within("#proposals_map .map-popup-dock") do
          expect(page).to have_css("a.map-popup-card--title[href^='/proposals/#{proposal.id}']")
          expect(page).to have_css(".map-popup-card--vote button[data-side='up']")
        end
        expect(page).not_to have_css(".leaflet-popup")
        expect(page).to have_css("#proposals_map .leaflet-marker-icon.-popup-open")

        find(".map-popup-dock--close[aria-label='#{I18n.t("custom.map.popup.close")}']").click

        expect(page).not_to have_css(".map-popup-dock")
        expect(page).not_to have_css(".leaflet-marker-icon.-popup-open")
      end
    end
  end

  describe "of a plan on the Vorhabenliste" do
    let(:area) do
      { "type" => "FeatureCollection", "features" => [{
        "type" => "Feature", "properties" => {},
        "geometry" => {
          "type" => "Polygon",
          "coordinates" => [[[11.58, 50.92], [11.60, 50.92], [11.60, 50.94], [11.58, 50.94], [11.58, 50.92]]]
        }
      }] }
    end
    let(:district) { create(:registered_address_district, name: "Lobeda") }
    let!(:plan) do
      plan = build(:municipal_plan, :published, title: "Square <b>redesign</b>")
      plan.map_location = build(:map_location, mappable: plan, latitude: 50.93, longitude: 11.59, zoom: 14,
                                               features: point_at(50.93, 11.59))
      plan.district_assignments.build(district: district)
      plan.save!
      plan
    end

    before do
      Setting["process.municipal_plans"] = "active"
      create(:map_location, mappable: district, features: area)
    end

    it "is the same card, linked to the plan, with its place and a named close button" do
      visit municipal_plans_path

      find(".js-municipal-plans-map-container .leaflet-marker-icon").click

      within(".js-municipal-plans-map-container #{popup}") do
        expect(page).to have_css("a.map-popup-card--title[href$='#{municipal_plan_path(plan)}']",
                                 exact_text: "Square <b>redesign</b>")
        expect(page).to have_css(".map-popup-card--rows", text: "Lobeda")
        expect(page).to have_css(".map-popup-card--footer:not(.-shared) .map-popup-card--more",
                                 text: I18n.t("custom.map.popup.more"))
        label = I18n.t("custom.map.popup.close")
        expect(page).to have_css(".leaflet-popup-close-button[aria-label='#{label}']")
      end
    end

    it "closes on Escape, from its marker and from inside the card" do
      visit municipal_plans_path

      marker = find(".js-municipal-plans-map-container .leaflet-marker-icon")
      marker.click
      expect(page).to have_css(popup)

      marker.send_keys(:escape)
      expect(page).not_to have_css(popup)

      marker.send_keys(:enter)
      expect(page).to have_css("#{popup} a.map-popup-card--title:focus")

      find("#{popup} a.map-popup-card--title").send_keys(:escape)
      expect(page).not_to have_css(popup)
      expect(page).to have_css(".js-municipal-plans-map-container .leaflet-marker-icon:focus")
    end

    it "lies inside the map once it is open, with its button in reach" do
      visit municipal_plans_path

      find(".js-municipal-plans-map-container .leaflet-marker-icon").click
      expect(page).to have_css("#{popup} .map-popup-card--more")

      # The map moves for a moment to make room.
      page.document.synchronize do
        inside = page.evaluate_script(<<~JS)
          (function() {
            var map = document.querySelector(".js-municipal-plans-map-container").getBoundingClientRect();
            var card = document.querySelector(".leaflet-popup.map-popup-card").getBoundingClientRect();

            return card.top >= map.top && card.bottom <= map.bottom && card.left >= map.left && card.right <= map.right;
          })()
        JS

        raise Capybara::ElementNotFound, "the popup runs out of the map" unless inside
      end
    end
  end

  # Mapbox is not loaded in the tests. A stand-in takes its place: a map of a
  # given size, a popup at a given place in it, and a record of how far the
  # popup asks the map to move when it opens.
  describe "on a Mapbox map" do
    let(:plans_marker) { "App.MunicipalPlansMap.mapbox.marker" }
    let(:offers_marker) { "App.OffersMap.mapbox.marker" }

    def open_mapbox_popup(marker_builder, map:, popup:, scrolled_by: 0)
      visit root_path

      page.evaluate_script(<<~JS)
        (function() {
          var original = window.mapboxgl;
          var handlers = {};
          var moves = [];

          var container = document.createElement("div");
          container.style.cssText = "position:fixed;top:0;left:0;overflow:hidden;" +
            "width:#{map[:width]}px;height:#{map[:height]}px;";

          var element = document.createElement("div");
          element.className = "mapboxgl-popup map-popup-card";
          element.style.cssText = "position:absolute;left:#{popup[:left]}px;top:#{popup[:top]}px;width:300px;";

          var content = document.createElement("div");
          content.className = "mapboxgl-popup-content";
          // Without the line around the card the heights below are the whole popup.
          content.style.border = "0";

          var card = document.createElement("div");
          card.style.height = "#{popup[:height]}px";

          content.appendChild(card);
          element.appendChild(content);
          container.appendChild(element);
          document.body.appendChild(container);

          window.mapboxgl = {
            Popup: function() {
              this.setHTML = function() { return this; };
              this.on = function(name, handler) { handlers[name] = handler; return this; };
              this.getElement = function() { return element; };
            },
            Marker: function() {
              this.setLngLat = function() { return this; };
              this.setPopup = function() { return this; };
            }
          };

          var map = {
            getContainer: function() { return container; },
            panBy: function(offset) { moves.push(offset); }
          };
          var feature = { geometry: { coordinates: [11.59, 50.93] }, properties: { title: "Square", url: "/square" } };
          var settings = { closePopupLabel: "Close", toPlanLabel: "Details", toOfferLabel: "Details" };

          try {
            #{marker_builder}(feature, settings, map);
            container.scrollTop = #{scrolled_by};
            handlers.open();
          } finally {
            window.mapboxgl = original;
          }

          var result = { moves: moves, height: Math.round(element.getBoundingClientRect().height),
                         scrolled_by: container.scrollTop };
          document.body.removeChild(container);

          return result;
        })()
      JS
    end

    # Regression: Mapbox puts a card below a marker in the middle of the map when
    # there is no room above it, and the card ran out of the lower edge of the map.
    it "moves the map of the Vorhabenliste until a card below its marker lies inside it" do
      opened = open_mapbox_popup(plans_marker, map: { width: 1245, height: 550 },
                                               popup: { left: 474, top: 292, height: 360 })

      expect(opened["moves"]).to eq [[0, 114]]
    end

    it "moves the map of the offers in the same way" do
      opened = open_mapbox_popup(offers_marker, map: { width: 1245, height: 550 },
                                                popup: { left: 474, top: 292, height: 360 })

      expect(opened["moves"]).to eq [[0, 114]]
    end

    it "moves the map sideways and down for a card in the upper right corner" do
      opened = open_mapbox_popup(plans_marker, map: { width: 1245, height: 550 },
                                               popup: { left: 960, top: 4, height: 360 })

      expect(opened["moves"]).to eq [[27, -8]]
    end

    it "leaves the map alone when the card lies inside it" do
      opened = open_mapbox_popup(plans_marker, map: { width: 1245, height: 550 },
                                               popup: { left: 474, top: 93, height: 360 })

      expect(opened["moves"]).to eq []
    end

    it "keeps a card taller than a narrow map inside it, so the card scrolls" do
      opened = open_mapbox_popup(plans_marker, map: { width: 358, height: 380 },
                                               popup: { left: 29, top: 12, height: 600 })

      expect(opened["height"]).to eq 346
      expect(opened["moves"]).to eq []
    end

    # A card that opens beyond the lower edge takes the focus there, and the
    # browser scrolls the map to show it until Mapbox scrolls back a moment later.
    it "measures the card where it lies on the map, not where the browser scrolled it to" do
      opened = open_mapbox_popup(plans_marker, map: { width: 358, height: 380 },
                                               popup: { left: 23, top: 359, height: 346 }, scrolled_by: 291)

      expect(opened["moves"]).to eq [[0, 337]]
      expect(opened["scrolled_by"]).to eq 0
    end

    # The maps of proposals, ideas, deficiency reports, budget investments and
    # projects open their popup empty and fill it once its card has arrived.
    def open_shared_mapbox_popup(map:, popup:, notice_height: 0)
      visit root_path

      page.evaluate_async_script(<<~JS)
        var done = arguments[0];
        var originalMapbox = window.mapboxgl;
        var originalAjax = $.ajax;
        var moves = [];
        var classes = [];

        var container = document.createElement("div");
        container.style.cssText = "position:fixed;top:0;left:0;overflow:hidden;" +
          "width:#{map[:width]}px;height:#{map[:height]}px;";

        var element = document.createElement("div");
        element.className = "mapboxgl-popup";
        element.style.cssText = "position:absolute;left:#{popup[:left]}px;top:#{popup[:top]}px;width:300px;";

        var content = document.createElement("div");
        content.className = "mapboxgl-popup-content";
        content.style.cssText = "border:0;overflow-y:auto;";

        var card = document.createElement("div");
        card.style.height = "#{popup[:height]}px";

        var close = document.createElement("button");
        close.className = "mapboxgl-popup-close-button";

        content.appendChild(card);
        content.appendChild(close);
        element.appendChild(content);
        container.appendChild(element);

        if (#{notice_height} > 0) {
          var notice = document.createElement("div");
          notice.className = "mapbox-instruction-overlay";
          notice.style.cssText = "position:absolute;left:0;right:0;bottom:0;transform:none;" +
            "padding:0;border:0;height:#{notice_height}px;";
          notice.textContent = "Notice";
          container.appendChild(notice);
        }

        document.body.appendChild(container);

        window.mapboxgl = {
          Popup: function() {
            this.setLngLat = function() { return this; };
            this.setHTML = function() { return this; };
            this.addTo = function() { return this; };
            this.addClassName = function(name) { classes.push(name); };
            this.setMaxWidth = function() {};
            this.getElement = function() { return element; };
          }
        };

        $.ajax = function() {
          return $.Deferred().resolve({ card: { title: "Pothole", url: "/deficiency_reports/1" }}).promise();
        };

        var map = {
          getContainer: function() { return container; },
          panBy: function(offset) { moves.push(offset); }
        };
        var click = {
          lngLat: [11.59, 50.93],
          features: [{ properties: { resource_type: "deficiency_report", id: 1 }}]
        };

        App.MapboxMapController.prototype.openMarkerPopup.call(map, click);

        setTimeout(function() {
          window.mapboxgl = originalMapbox;
          $.ajax = originalAjax;

          var result = { moves: moves, classes: classes, close_label: close.getAttribute("aria-label"),
                         height: Math.round(element.getBoundingClientRect().height) };
          document.body.removeChild(container);

          done(result);
        }, 100);
      JS
    end

    # Regression: on the map of the deficiency reports a card below its marker ran
    # out of the lower edge of the map; only the maps of the Vorhabenliste and
    # of the offers moved to make room.
    it "moves the shared map until a card below its marker lies inside it" do
      opened = open_shared_mapbox_popup(map: { width: 1245, height: 550 },
                                        popup: { left: 474, top: 292, height: 360 })

      expect(opened["moves"]).to eq [[0, 114]]
      expect(opened["classes"]).to include "map-popup-card"
    end

    it "keeps the card above the notice that lies over the lower edge of the map" do
      opened = open_shared_mapbox_popup(map: { width: 1245, height: 550 },
                                        popup: { left: 474, top: 292, height: 360 }, notice_height: 24)

      expect(opened["moves"]).to eq [[0, 138]]
    end

    it "lets a card taller than the room above the notice scroll inside its popup" do
      opened = open_shared_mapbox_popup(map: { width: 358, height: 380 },
                                        popup: { left: 29, top: 12, height: 600 }, notice_height: 24)

      expect(opened["height"]).to eq 322
      expect(opened["moves"]).to eq []
    end
  end
end
