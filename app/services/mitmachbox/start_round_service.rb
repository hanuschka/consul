# Starts the next round of a Mitmachbox survey series as a new phase of the
# same projekt: a platform round (a draft with the questions of the source's
# published version, in the source's own platform project) and the phase that
# carries it. Both exist or neither does: the phase is created inside a
# transaction and the platform call runs in it, so any Mitmachbox::Error rolls
# the phase back and is re-raised. Answers, boxes and run dates do not come
# along; the two settings below do.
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

    ProjektPhase.transaction do
      phase = ProjektPhase::MitmachboxPhase.create!(
        projekt: @source_phase.projekt,
        active: true,
        phase_tab_name: phase_name(number)
      )
      copy_settings(phase)

      round = client.surveys.start_round(source_id, title: Mitmachbox::SurveyAttributes.new(phase).title)
      phase.update_columns(mitmachbox_survey_id: round["id"].to_s)
      @round_number = round["round_number"] || number

      phase
    end
  end

  private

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
