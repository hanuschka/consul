(function() {
  "use strict";
  App.IframeFilter = {
    blurIframes: function() {
      var iframeMetaSetting = document.querySelector("meta[name='two-click-iframes']");

      if (!iframeMetaSetting || iframeMetaSetting.getAttribute("content") !== "true") return;

      const texts = iframeMetaSetting.dataset;

      if ($('.admin-content iframe[src*="matomo"]').length > 0) {
        return false;
      }

      // $('iframe').each( function() {
      $('iframe').not('[name="votingFrame"], [sandbox="allow-scripts"], .js-iframe-dont-render-overlay-note').each( function() {
        var $iframe = $(this);

        if ($iframe.parent('.iframe-wrapper').length > 0) return;

        $iframe.wrap( "<div class='iframe-wrapper js-iframe-consent-wrapper'></div>" );
        $iframe.after(App.IframeFilter.buildExplainer(texts, App.IframeFilter.host($iframe.attr("data-src"))));
      })
    },

    // The provider by name, from the address that is loaded on consent: "openstreetmap.org".
    host: function(src) {
      if (!src) return "";

      try {
        return new URL(src, window.location.href).hostname.replace(/^www\./, "");
      } catch (error) {
        return "";
      }
    },

    // A calm field in place of the frame (Tobias, 06.12.2026, galerie/iframe): whose content it
    // is, what loading it does, the way to the privacy policy and the button to load it.
    buildExplainer: function(texts, host) {
      const fill = function(text) { return (text || "").replace("%{host}", host); };
      const $icon = $("<span class='iframe-consent-icon' aria-hidden='true'><span class='fas fa-globe'></span></span>");
      const $title = $("<p class='iframe-consent-title'></p>")
        .text(host ? fill(texts.title) : (texts.titleWithoutHost || ""));
      const $text = $("<p class='iframe-explainer-text'></p>")
        .text((host ? fill(texts.text) : (texts.textWithoutHost || texts.explainerText || "")) + " ");
      const privacy = (texts.privacy || "").split("%{link}");

      if (privacy.length === 2 && texts.privacyUrl) {
        const $link = $("<a></a>").attr("href", texts.privacyUrl).text(texts.privacyLink);
        $text.append(document.createTextNode(privacy[0]), $link, document.createTextNode(privacy[1]));
      }

      const $consentButton = $("<button type='button' class='button js-iframe-consent-button iframe-consent-button'></button>")
        .text(texts.consentButton);

      return $("<div class='iframe-explainer iframe-consent js-iframe-consent-explainer'></div>")
        .append($icon, $title, $text, $consentButton);
    },

    initialize: function() {
      var iframeMetaSetting = document.querySelector("meta[name='two-click-iframes']");

      if (iframeMetaSetting && iframeMetaSetting.getAttribute("content") === 'true' ) {
        App.IframeFilter.blurIframes();

        $("body").on("click", ".js-iframe-consent-button", function(event) {
          event.preventDefault();

          var $iframe = $(this).closest('.iframe-wrapper').find('iframe');
          $iframe.attr('src', $iframe.attr('data-src'));

          $(this).closest('.iframe-explainer').hide();

          // The button is gone with its note: the keyboard goes on in what it loaded.
          $iframe.trigger('focus');
        });
      }
    }
  }
}).call(this);
