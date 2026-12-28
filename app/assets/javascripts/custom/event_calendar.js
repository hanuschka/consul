(function() {
  "use strict";

  // The calendar of events (Projekts::ProjektEvents::CalendarComponent): a day with events
  // is a link to the same page with that day chosen. Here it shows the events of the day
  // below the table without loading the page anew and keeps the address in step.
  App.EventCalendar = {
    initialized: false,

    initialize: function() {
      if (!this.initialized) {
        $(document).on("click", "[data-dt-calendar-day]", this.choose.bind(this));
        this.initialized = true;
      }
    },

    choose: function(event) {
      var link = event.currentTarget;
      var calendar = link.closest("[data-dt-calendar]");
      var day = calendar && document.getElementById(link.getAttribute("data-dt-calendar-day"));

      if (!day || event.metaKey || event.ctrlKey || event.shiftKey || event.button > 0) {
        return;
      }

      event.preventDefault();

      calendar.querySelectorAll(".dt-calendar--daylist").forEach(function(list) {
        list.hidden = list !== day;
      });
      calendar.querySelectorAll("[data-dt-calendar-day]").forEach(function(other) {
        if (other === link) {
          other.setAttribute("aria-current", "true");
        } else {
          other.removeAttribute("aria-current");
        }
      });
      calendar.querySelectorAll(".dt-calendar--cell.-selected").forEach(function(cell) {
        cell.classList.remove("-selected");
      });
      link.closest(".dt-calendar--cell").classList.add("-selected");

      if (window.history && window.history.replaceState) {
        window.history.replaceState(window.history.state, "", link.href.split("#")[0]);
      }

      // Where the list of the day is out of sight (a phone), it comes into view.
      var rect = day.getBoundingClientRect();
      if (rect.top > window.innerHeight - 80) {
        day.scrollIntoView({ block: "start", behavior: "smooth" });
      }
    }
  };
}).call(this);
