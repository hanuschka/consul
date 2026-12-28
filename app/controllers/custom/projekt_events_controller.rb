class ProjektEventsController < ApplicationController
  include CustomHelper
  include ProposalsHelper
  include ProjektControllerHelper
  include LandingPageResolvable

  before_action :check_projekt_events_page_enabled, only: :index

  skip_authorization_check
  has_filters %w[incoming all past], only: [:index]

  def index
    resolve_landing_page_from_slug
    events = listed_events
    @calendar_events = events if event_views.current?("calendar")
    @current_filter = current_events_filter(events)
    order = @current_filter == "incoming" ? :asc : :desc

    @projekt_events =
      events
        .send("sort_by_#{@current_filter}")
        .reorder(datetime: order)
        .page(params[:page]).per(10)

    respond_to do |format|
      format.html do
        if Setting.new_design_enabled?
          render :index_new
        else
          render :index
        end
      end
    end
  end

  # The page of one event. The project page and the home page lead here as well, so it
  # does not depend on the setting of the list of events. As .ics the same event is a
  # calendar file for the own calendar.
  def show
    @projekt_event = ProjektEvent.with_active_projekt.find(params[:id])

    respond_to do |format|
      format.html do
        resolve_landing_page_for_projekt(@projekt_event.projekt)
        @events_list_path = events_list_path
      end
      format.ics do
        ical = ProjektEventIcal.new(@projekt_event, url: projekt_event_url(@projekt_event), host: request.host)
        send_data ical.to_s, type: "text/calendar; charset=utf-8", disposition: "attachment",
                             filename: ical.filename
      end
    end
  end

  private

    def check_projekt_events_page_enabled
      raise FeatureFlags::FeatureDisabled, :projekt_events_page unless projekt_events_page_enabled?
    end

    def projekt_events_page_enabled?
      Setting["extended_feature.general.enable_projekt_events_page"].present?
    end

    # The events of the instance or of the landing page, narrowed by the search; the list
    # and the calendar show the same.
    def listed_events
      events = ProjektEvent.with_active_projekt
      events = events.where(projekts: { id: landing_page_scoped_projekt_ids }) if @landing_page.present?
      events = events.search(params[:search]) if params[:search].present?
      events
    end

    def current_events_filter(events)
      ProjektEvent.list_filter(events, params[:filter])
    end

    # Tiles or the calendar, chosen in the switch of the list head; the choice stays in the
    # cookie "events_view". Until a visitor chooses, the list opens on the tiles, an address
    # with a month on the calendar. A chosen view wins over the address, so that the switch
    # (which loads the page again with its address) never springs back.
    def event_views
      @event_views ||= Resources::List::Views.new(cookies, **event_views_options)
    end
    helper_method :event_views

    def event_views_options
      calendar = { key: "calendar", icon: "far fa-calendar-alt",
                   label: t("custom.projekt_events.views.calendar") }
      { available: ["tiles", calendar], cookie: "events_view",
        default: params[:month].present? ? "calendar" : "tiles" }
    end
    helper_method :event_views_options

    # Where the list of events is, for the way back: that of the landing page of the
    # project where it has one. Nothing where the instance offers no list.
    def events_list_path
      return unless projekt_events_page_enabled?

      @landing_page.present? ? landing_page_events_path(@landing_page.slug) : projekt_events_path
    end
end
