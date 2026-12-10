# Starts the next round of a Mitmachbox survey series as a new phase of the
# same projekt: a platform round (a draft with the questions of the source's
# published version, in the source's own platform project) and the phase that
# carries it. Both exist or neither does: the phase is created inside a
# transaction and the platform call runs in it, so any Mitmachbox::Error rolls
# the phase back and is re-raised. Answers, boxes and run dates do not come
# along; the two settings below do.
#
# The projekt is not touched while the platform call runs (the phase is
# created under no_touching) but once after the commit.
#
# When the platform does not answer (ConnectionError) the round may exist
# anyway. The series is read once more: a successor round with exactly the
# title this request sent (it ends in "(#<new phase id>)", so it cannot be a
# second admin's round) that no visible phase carries is bound to the new
# phase and the start counts as done; anything else rolls back.
class Mitmachbox::StartRoundService < ApplicationService
  ROUND_SUFFIX = / – (?:Runde|Round) \d+\z/
  COPIED_SETTING_KEYS = [
    "feature.general.answer_survey_online",
    ProjektPhase::MitmachboxPhase::CONFIRMATION_LEVEL_KEY
  ].freeze

  # The number of the round the platform created (set by #call).
  attr_reader :round_number

  def initialize(source_phase:, acting_user:)
    @source_phase = source_phase
    @acting_user = acting_user
  end

  def call
    source_id = @source_phase.mitmachbox_survey_id
    number = (client.surveys.find(source_id)["round_number"] || 1) + 1

    phase = ActiveRecord::Base.no_touching do
      ProjektPhase.transaction do
        phase = ProjektPhase::MitmachboxPhase.create!(
          projekt: @source_phase.projekt,
          active: true,
          phase_tab_name: phase_name(number)
        )
        copy_settings(phase)

        round = start_round(source_id, phase, number)
        phase.update_columns(mitmachbox_survey_id: round["id"].to_s)
        @round_number = round["round_number"] || number

        phase
      end
    end
    @source_phase.projekt.touch

    phase
  end

  private

    # The platform's answer for the new round, a Hash with at least an id. A
    # 2xx without an id is an error (nothing to bind the phase to).
    def start_round(source_id, phase, number)
      title = Mitmachbox::SurveyAttributes.new(phase).title

      begin
        round = client.surveys.start_round(source_id, title: title)
      rescue Mitmachbox::ConnectionError => e
        round = round_created_despite(e, source_id, title, number)
      end

      return round if round.is_a?(Hash) && round["id"].present?

      raise Mitmachbox::Error, "Mitmachbox did not return the id of the new round"
    end

    # The successor round of the source when the series shows one with the
    # title this request sent and no visible phase carries it yet; else the
    # original error is raised (also when the series cannot be read again).
    def round_created_despite(error, source_id, title, number)
      successor = Array(client.surveys.find(source_id)["series"]).find do |entry|
        entry.is_a?(Hash) && entry["round_number"] == number
      end
      survey = successor && client.surveys.find(successor["id"])

      unless survey.is_a?(Hash) && survey["id"].present? && survey["title"] == title &&
             !ProjektPhase.exists?(type: "ProjektPhase::MitmachboxPhase", mitmachbox_survey_id: survey["id"].to_s)
        raise error
      end

      { "id" => survey["id"], "round_number" => number }
    rescue Mitmachbox::Error
      raise error
    end

    def phase_name(number)
      title = @source_phase.title.to_s.sub(ROUND_SUFFIX, "")

      I18n.t("adm.projekts.phases.mitmachbox_rounds.phase_name", title: title, n: number)
    end

    def copy_settings(phase)
      COPIED_SETTING_KEYS.each do |key|
        value = @source_phase.settings.find_by(key: key)&.value
        phase.settings.find_or_initialize_by(key: key).update!(value: value) unless value.nil?
      end
    end

    def client
      @client ||= Mitmachbox::Client.new(acting_user: @acting_user)
    end
end
