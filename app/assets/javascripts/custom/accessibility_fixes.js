(function() {
  "use strict";
  App.AccessibilityFixes = {

    // The head of an item is a button named by its own words (mjAccordion.js opens it with
    // Enter and Space).
    updateMjAccordion: function() {
      $('.mj_accordion_item').addClass('js-prevent-key-scroll focusable')
      $('.mj_accordion_item').attr({ tabindex: '0', role: 'button' })
      $('.mj_accordion_content').attr('aria-live', 'polite')

      $('.mj_accordion_item').each( function() {
        $(this).attr('aria-expanded', $(this).hasClass('active'))
      })
    },

    // Foundation marks an accordion up as tabs: a tablist whose items hold the tab panels.
    // Each item is a disclosure instead: the title a button with aria-expanded, the content
    // a plain block. The roles are also stored in the HTML of older content blocks, so they
    // are corrected in the page, after Foundation has set them up and after each toggle.
    fixAccordionRoles: function(accordion) {
      var $accordion = $(accordion);

      $accordion.removeAttr("role");
      $accordion.children("[data-accordion-item]").removeAttr("role");
      $accordion.find("> [data-accordion-item] > a").attr("role", "button").removeAttr("aria-selected");
      $accordion.find("> [data-accordion-item] > [data-tab-content]").removeAttr("role");
    },

    fixAccordionRolesOnEvent: function(event) {
      App.AccessibilityFixes.fixAccordionRoles(event.currentTarget);
    },

    // Escape closes the submenus of the header bar that the pointer or the focus holds open
    // (WCAG 1.4.13). -esc-dismissed outweighs :hover and :focus-within in the stylesheets;
    // aria-expanded goes back to false for the submenus a pointer opened (responsive_menu.js).
    // The phone menu closes on Escape as a whole.
    dismissOpenMenuItems: function(event) {
      if (event.which !== 27) return;

      var openItems = Array.prototype.filter.call(
        document.querySelectorAll(".main-menu li.nav-element:hover, .main-menu li.nav-element:focus-within"),
        function(item) {
          return !item.closest("#responsive-menu") && item.querySelector(":scope > ul.nav-flyout-block");
        }
      );

      if (openItems.length === 0) return;

      event.preventDefault();
      App.AccessibilityFixes.dismissMenuItems($(openItems));
    },

    dismissMenuItems: function($items) {
      $items.addClass("-esc-dismissed");
      $items.filter("[aria-expanded]").attr("aria-expanded", "false");
      $items.children("[data-navbar-toggle], .js-toggle-mobile-flyout-item").attr("aria-expanded", "false");
    },

    // A dismissed submenu opens again once neither the pointer nor the focus is on its entry.
    undismissAfterPointer: function() {
      if (this.contains(document.activeElement)) return;

      $(this).removeClass("-esc-dismissed");
    },

    undismissAfterFocus: function(event) {
      if (this.contains(event.relatedTarget) || this.matches(":hover")) return;

      $(this).removeClass("-esc-dismissed");
    },

    clickLabelAdjasentButton: function($label) {
      var inputFileId = $label.attr('for')
      var inputFileIdString = '#' + inputFileId
      $(inputFileIdString).trigger('click');
    },

    initialize: function() {
      App.AccessibilityFixes.updateMjAccordion();

      $("[data-accordion]").each(function() {
        App.AccessibilityFixes.fixAccordionRoles(this);
      });

      $(document)
        .off(".accordionRoles")
        .on(
          "init.zf.accordion.accordionRoles down.zf.accordion.accordionRoles up.zf.accordion.accordionRoles",
          "[data-accordion]",
          App.AccessibilityFixes.fixAccordionRolesOnEvent
        );

      $('body').on('keyup', '.js-access-label-to-button', function(event) {
        if (event.which === 13) {
          event.preventDefault()
          var $label = $(this)
          App.AccessibilityFixes.clickLabelAdjasentButton($label)
        }
      })

      $('body').on('keyup', '.js-access-toggle-projekt-filter-checkbox', function(event) {
        if ( event.which === 32 || // space
             event.which === 13  ) { // enter
          $(this).siblings('input').trigger('click');
        }
      })

      $('body').on('keydown', '.js-prevent-key-scroll', function(event) {
        if ( event.which === 37 ||  // left arrow
             event.which === 38 ||  // up arrow
             event.which === 39 ||  // right arrow
             event.which === 40 ||  // down arrow
             event.which === 32     // space
           ) {
          event.preventDefault();
        }
      })

      $('body').on('keyup', '.js-icon-toggle-child-projekts', function(event) {
        event.preventDefault();
        var $toggleArrow = $(this);
        var arrowExpanded = $toggleArrow.attr('aria-expanded') == "true"

        if ( ( event.which === 38 && arrowExpanded  ) || // up arrow and expanded
             ( event.which === 40 && !arrowExpanded ) ) { // down arrow and closed
          App.Projekts.toggleChildrenInSidebar($toggleArrow.closest('li'))
        }
      })

      $('body').on('keyup', '.js-icon-toggle-budget-phases', function(event) {
        event.preventDefault();
        var $toggleArrow = $(this);
        var $phase = $(this).closest('.sidebar-projekt-phase')
        var arrowExpanded = $toggleArrow.attr('aria-expanded') == "true"

        if ( ( event.which === 38 && arrowExpanded  ) || // up arrow and expanded
             ( event.which === 40 && !arrowExpanded ) ) { // down arrow and closed

          $toggleArrow.attr('aria-expanded', !arrowExpanded)
          $phase.toggleClass('-steps-open', !arrowExpanded)
        }
      });

      $('body').on('keyup', '.js-access-top-level-menu', function(event) {
        if ( !$(event.target).hasClass('js-access-top-level-menu') ) { return false }

        var $menuItem = $(this);
        var menuItemExpanded = $menuItem.attr('aria-expanded') == "true"

        if ( event.which === 9 && this === document.activeElement  ) { // tab button pressed
          $('ul.nav-flyout-block').hide()
        }

        if ( event.which === 38 && menuItemExpanded && $(document.activeElement).hasClass('js-access-top-level-menu')) { // up arrow and menu expanded
          $menuItem.attr('aria-expanded', false)
          $menuItem.children('ul.nav-flyout-block').hide()
        }

        if ( event.which === 40 && !menuItemExpanded && $(document.activeElement).hasClass('js-access-top-level-menu')) { // down arrow and menu closed
          $menuItem.attr('aria-expanded', true)
          $menuItem.children('ul.nav-flyout-block').show()
        }

        if ( event.which === 40 && menuItemExpanded && $(document.activeElement).hasClass('js-access-top-level-menu')) { // down arrow and menu expanded
          $menuItem.children('ul.nav-flyout-block').first().children('li.flyout-item').first().focus()
        }

        if ( event.which === 39 && $(document.activeElement).hasClass('js-access-top-level-menu')) { // right arrow
          $menuItem.attr('aria-expanded', false)
          $menuItem.children('ul.nav-flyout-block').hide()
          $menuItem.next().focus()
        }

        if ( event.which === 37 && $(document.activeElement).hasClass('js-access-top-level-menu')) { // left arrow
          $menuItem.attr('aria-expanded', false)
          $menuItem.children('ul.nav-flyout-block').hide()
          $menuItem.prev().focus()
        }

        if ( event.which === 27 ) { // escape
          $menuItem.attr('aria-expanded', false)
          $menuItem.children('ul.nav-flyout-block').hide()
        }

        if ( event.which === 13 && $(document.activeElement).hasClass('js-access-top-level-menu') ) {

          if ( $(document.activeElement).find('.flyout-item-name > a').length ) {
            $(document.activeElement).find('.flyout-item-name > a').first()[0].click()

          } else if ( $(document.activeElement).children("a.home-items-icon").length  ) {
            $(document.activeElement).children("a.home-items-icon").first()[0].click()

          } else if ( $(document.activeElement).children("a.notifications").length  ) {
            $(document.activeElement).children("a.notifications").first()[0].click()

          }
        }

      })

      // The link of a menu entry: its own child, or inside its name wrapper
      // (projects and the other entries of a menu without navbar items)
      function entryLink($li) {
        return $li.find('> a, > .flyout-item-name > a, > .projekt-name-group > .flyout-item-name > a').first();
      }

      // Keyboard navigation for [data-navbar] items
      $('body').on('keydown', '[data-navbar] li.nav-element.top-level-item', function(event) {
        var $li = $(this);
        var expanded = $li.attr('aria-expanded') === 'true';

        if (event.which === 40) { // down arrow
          event.preventDefault();
          if (!expanded && $li.children('ul.nav-flyout-block').length) {
            $li.attr('aria-expanded', 'true');
            $li.children('button[data-navbar-toggle]').attr('aria-expanded', 'true');
            entryLink($li.find('> ul.nav-flyout-block > li:first-child')).focus();
          } else if (expanded) {
            entryLink($li.find('> ul.nav-flyout-block > li:first-child')).focus();
          }
        }

        if (event.which === 38) { // up arrow
          event.preventDefault();
          if (expanded) {
            $li.attr('aria-expanded', 'false');
            $li.children('button[data-navbar-toggle]').attr('aria-expanded', 'false');
          }
        }

        if (event.which === 39) { // right arrow
          event.preventDefault();
          var $nextLi = $li.next('li.nav-element.top-level-item');
          if ($nextLi.length) entryLink($nextLi).focus();
        }

        if (event.which === 37) { // left arrow
          event.preventDefault();
          var $prevLi = $li.prev('li.nav-element.top-level-item');
          if ($prevLi.length) entryLink($prevLi).focus();
        }

        if (event.which === 27) { // escape
          event.preventDefault();
          $li.attr('aria-expanded', 'false');
          $li.children('button[data-navbar-toggle]').attr('aria-expanded', 'false');
        }
      });

      $('body').on('keydown', '[data-navbar] li.nav-element.flyout-item', function(event) {
        event.stopPropagation(); // don't bubble to top-level handler
        var $li = $(this);
        var expanded = $li.attr('aria-expanded') === 'true';

        if (event.which === 40) { // down arrow
          event.preventDefault();
          var $nextLi = $li.next('li.flyout-item');
          if ($nextLi.length) entryLink($nextLi).focus();
        }

        if (event.which === 38) { // up arrow
          event.preventDefault();
          var $prevLi = $li.prev('li.flyout-item');
          if ($prevLi.length) {
            entryLink($prevLi).focus();
          } else {
            var $parentLi = $li.closest('ul.nav-flyout-block').closest('li.nav-element');
            $parentLi.attr('aria-expanded', 'false');
            $parentLi.children('button[data-navbar-toggle]').attr('aria-expanded', 'false');
            entryLink($parentLi).focus();
          }
        }

        if (event.which === 39) { // right arrow — open nested flyout
          if ($li.children('ul.nav-flyout-block').length) {
            event.preventDefault();
            $li.attr('aria-expanded', 'true');
            $li.children('button[data-navbar-toggle]').attr('aria-expanded', 'true');
            entryLink($li.find('> ul.nav-flyout-block > li:first-child')).focus();
          }
        }

        if (event.which === 37) { // left arrow — close flyout, return to parent
          event.preventDefault();
          var $parentLi = $li.closest('ul.nav-flyout-block').closest('li.nav-element');
          $parentLi.attr('aria-expanded', 'false');
          $parentLi.children('button[data-navbar-toggle]').attr('aria-expanded', 'false');
          entryLink($parentLi).focus();
        }

        if (event.which === 27) { // escape — close all flyouts, focus back on the entry that opened them
          event.preventDefault();
          var $topLevelLi = $li.closest('li.top-level-item');

          $('[data-navbar] li.nav-element[aria-expanded="true"]').attr('aria-expanded', 'false');
          $('[data-navbar] button[aria-expanded="true"]').attr('aria-expanded', 'false');
          App.AccessibilityFixes.dismissMenuItems($li.parents('li.nav-element'));
          entryLink($topLevelLi).focus();
        }
      });

      $(document).off('keydown.menuEscape').on('keydown.menuEscape', App.AccessibilityFixes.dismissOpenMenuItems);
      $('body').on('mouseleave', '.main-menu li.nav-element.-esc-dismissed', App.AccessibilityFixes.undismissAfterPointer);
      $('body').on('focusout', '.main-menu li.nav-element.-esc-dismissed', App.AccessibilityFixes.undismissAfterFocus);

      $('body').on('keyup', '.js-access-flyout-menu-item', function(event) {
        event.preventDefault();
        var $menuItem = $(this);
        var menuItemExpanded = $menuItem.attr('aria-expanded') == "true"

        if ( event.which === 39 && !menuItemExpanded && $(document.activeElement).children("ul.nav-flyout-block").length ) { // right arrow
          $menuItem.attr('aria-expanded', true)
          $menuItem.children('ul.nav-flyout-block').show()
        }

        if ( event.which === 39 && menuItemExpanded ) { // right arrow
          $menuItem.find('li.flyout-item').first().focus()
        }

        if ( event.which === 37 && menuItemExpanded ) { // left arrow
          $menuItem.attr('aria-expanded', false)
          $menuItem.children('ul.nav-flyout-block').hide()
        }

        if ( event.which === 37 && !menuItemExpanded ) { // left arrow
          $menuItem.parent().closest('li.flyout-item').focus()
          $menuItem.parent().closest('li.flyout-item').attr('aria-expanded', false)
          $menuItem.parent().closest('li.flyout-item').children('ul.nav-flyout-block').hide()
        }

        if ( event.which === 38 && !menuItemExpanded && $(document.activeElement).hasClass('js-access-flyout-menu-item') )  { // up arrow
          if ( $menuItem.parent().parent().hasClass('js-access-top-level-menu') && !$menuItem.prev().length ) {
            $(document.activeElement).parent().parent().focus();
          } else {
            $menuItem.prev().focus()
          }
        }

        if ( event.which === 40 && !menuItemExpanded && $(document.activeElement).hasClass('js-access-flyout-menu-item') )  { // down arrow
          $menuItem.next().focus()
        }

        if ( event.which === 13 && $(document.activeElement).hasClass('js-access-flyout-menu-item') ) { // click on link
          if ( $(document.activeElement).children('.projekt-name-group').find('a[tabindex="-1"]').length ) {
            $(document.activeElement).children('.projekt-name-group').find('a[tabindex="-1"]').first()[0].click()
          } else if ( $(document.activeElement).children('a[tabindex="-1"]').length ) {
            $(document.activeElement).children('a[tabindex="-1"]').first()[0].click()
          }
        }

      })

    }
  };
}).call(this);
