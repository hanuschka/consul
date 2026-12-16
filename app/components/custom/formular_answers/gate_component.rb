# frozen_string_literal: true

# What stands in place of a formular that somebody may not fill in (Tobias, 06.12.2026,
# galerie/formulare): the card of an empty list (Resources::List::EmptyComponent) with a
# title, the sentence the backend has always given, and for a visitor who is not signed in
# the buttons to sign in and to register. A reason that is a short statement of its own
# (the phase is over) is the title; any other gets a title in front of its sentence.
#
#   render FormularAnswers::GateComponent.new(projekt_phase, :not_logged_in)
class FormularAnswers::GateComponent < ApplicationComponent
  LOGIN = %i[not_logged_in guest_not_logged_in].freeze
  SPECIFIC = %i[past_regular_formular_cutoff_date submissions_limit_reached].freeze
  STATEMENTS = %i[past_regular_formular_cutoff_date phase_expired phase_not_active phase_not_current].freeze
  ICONS = { login: "user", done: "check", time: "calendar-alt", other: "lock" }.freeze

  attr_reader :projekt_phase, :problem
  delegate :link_to_signin, :link_to_signup, :link_to_guest_signin, :link_to_sms_signin,
           :link_to_enter_missing_user_data, :link_to_verify_account, to: :helpers

  def initialize(projekt_phase, problem)
    @projekt_phase = projekt_phase
    @problem = problem&.to_sym
  end

  def render?
    problem.present?
  end

  private

    def login?
      problem.in?(LOGIN)
    end

    def guests?
      problem == :guest_not_logged_in
    end

    def group
      return :login if login?
      return :done if problem == :submissions_limit_reached
      return :time if problem.in?(STATEMENTS)

      :other
    end

    def icon
      ICONS.fetch(group)
    end

    def title
      return backend_sentence if group == :time

      t("custom.formular_answer.gate.#{group}.title")
    end

    def sentence
      return if group == :time
      return t("custom.formular_answer.gate.login.text") if login?

      backend_sentence
    end

    # The text that the phase has always shown here, with its links.
    def backend_sentence
      namespace = problem.in?(SPECIFIC) ? "formular_phase" : "shared"

      helpers.sanitize(
        t("custom.projekt_phases.permission_problem.new_button_component.#{namespace}.#{problem}",
          sign_in: link_to_signin(intended_path: return_path, projekt_phase: projekt_phase),
          sign_up: link_to_signup(intended_path: return_path),
          guest_sign_in: link_to_guest_signin(intended_path: return_path),
          enter_missing_user_data: link_to_enter_missing_user_data(projekt_phase: projekt_phase),
          verify: link_to_verify_account,
          city: Setting["org_name"],
          geozones: projekt_phase.geozone_restrictions_formatted,
          age_restriction: projekt_phase.age_restriction_formatted,
          restricted_streets: projekt_phase.street_restrictions_formatted,
          individual_group_values: projekt_phase.individual_group_value_restriction_formatted)
      )
    end

    # Back to the formular after signing in.
    def return_path
      CGI.escape(page_path(projekt_phase.projekt.page.slug, projekt_phase_id: projekt_phase.id))
    end

    def sms_hint
      link_to_sms_signin(projekt_phase: projekt_phase, intended_path: return_path)
    end
end
