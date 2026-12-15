# frozen_string_literal: true

# Who may take part: one line per condition the phase of the entry sets (where one lives, the address, the age, a group), the account
# it asks for, the time it runs and the area the project concerns. Only what is set is
# listed; account and time always stand. It is read before one takes part (answers a poll,
# supports a proposal), on a phone as on a wide screen, so that nobody starts who may not.
#
# The side column (ResourcePage::AsideComponent) shows it below the support, for every entry
# that belongs to a phase, so that the text of the entry stays undisturbed; entries without a
# phase have no conditions. The poll page says it in its head, before the first question.
# The form of the lines is the one of every list of facts (ResourcePage::FactsComponent).
class ResourcePage::ConditionsComponent < ApplicationComponent
  # So many streets the line names; the rest it counts.
  STREETS_LISTED = 6
  KEYS = "custom.shared.detail.conditions"

  attr_reader :resource

  # side: the slim form of the side column, one line below the other
  def initialize(resource:, heading_level: 2, side: false)
    @resource = resource
    @heading_level = heading_level
    @side = side
  end

  # After the end nobody takes part any more.
  def render?
    phase.present? && !phase.expired?
  end

  def rows
    @rows ||= [test_mode_row, place_row, address_row, age_row, group_row, account_row, period_row,
               concerns_row].compact
  end

  def call
    render ResourcePage::FactsComponent.new(title: t("#{KEYS}.title"), items: rows, title_id: title_id,
                                            heading_level: @heading_level, side: @side,
                                            html_class: "dt-detail-conditions")
  end

  # Unique on a page that shows several entries (a project page).
  def title_id
    "detail-conditions-title-#{resource.class.model_name.param_key}-#{resource.id}"
  end

  private

    def phase
      @phase ||= resource.try(:projekt_phase)
    end

    def row(key, icon, text)
      return if text.blank?

      { icon: icon, label: t("#{KEYS}.#{key}"), text: text }
    end

    def place_row
      text = case phase.geozone_restricted
             when "only_citizens"
               t("#{KEYS}.citizens", city: Setting["org_name"])
             when "only_geozones"
               phase.geozone_restrictions_formatted
             when "only_streets"
               streets
             end

      row(:place, "fas fa-map-marker-alt", text)
    end

    def streets
      names = phase.registered_address_streets.map(&:name).sort
      listed = names.first(STREETS_LISTED).join(", ")
      return listed if names.size <= STREETS_LISTED

      t("#{KEYS}.more", list: listed, count: names.size - STREETS_LISTED)
    end

    def address_row
      key = phase.registered_address_grouping_restriction
      return if key.blank? || key == "no_restriction"

      row(:address, "fas fa-home", Array(phase.registered_address_grouping_restrictions.to_h[key]).join(", "))
    end

    # The name of the age range as the administration wrote it (age_restriction_formatted
    # writes it in small letters, for the middle of a sentence).
    def age_row
      row(:age, "fas fa-user", phase.age_restriction&.name)
    end

    def group_row
      row(:group, "fas fa-users", phase.individual_group_values.map(&:name).join(", "))
    end

    # A poll in test mode keeps no vote: going live deletes them all. Said first, so that
    # nobody takes a test vote for a real one.
    def test_mode_row
      return unless resource.is_a?(Poll) && !resource.live?

      row(:test_mode, "fas fa-flask", t("#{KEYS}.test_mode_text"))
    end

    def account_row
      row(:account, "fas fa-sign-in-alt", t("#{KEYS}.account_#{phase.user_status.presence || "registered"}"))
    end

    def period_row
      return if phase.end_date.blank?

      to = l(phase.end_date.to_date, format: :long)
      text = if phase.start_date.present?
               t("#{KEYS}.period_range", from: l(phase.start_date.to_date, format: :long), to: to)
             else
               t("#{KEYS}.period_until", to: to)
             end

      row(:period, "far fa-calendar", text)
    end

    # Which area the project is about: not a condition, but what the old side column said.
    def concerns_row
      return if phase.projekt.blank?

      row(:concerns, "far fa-map", helpers.prepare_geo_affiliation_name(resource))
    end
end
