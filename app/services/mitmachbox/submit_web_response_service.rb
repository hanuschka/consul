class Mitmachbox::SubmitWebResponseService
  def self.call(projekt_phase:, user:, survey_version_id:, answers:, access_code: nil)
    new(projekt_phase: projekt_phase, user: user, survey_version_id: survey_version_id,
        answers: answers, access_code: access_code).call
  end

  def initialize(projekt_phase:, user:, survey_version_id:, answers:, access_code: nil)
    @projekt_phase = projekt_phase
    @user = user
    @survey_version_id = survey_version_id
    @answers = answers
    @access_code = access_code
  end

  # On a project with Teilnahmecodes the platform takes the code as the
  # participant and ignores participant_key. A refused code raises
  # Mitmachbox::ValidationError before anything is recorded here.
  def call
    receipt = client.responses.create(
      @projekt_phase.mitmachbox_survey_id,
      participant_key: participant_key,
      survey_version_id: @survey_version_id,
      answers: @answers,
      confirmation: Mitmachbox::ConfirmationFor.call(user: @user, phase: @projekt_phase),
      access_code: @access_code
    )
    record_participation!

    receipt["status"]
  end

  private

    def participant_key
      Mitmachbox.participant_key(user_id: @user.id, survey_version_id: @survey_version_id)
    end

    def record_participation!
      MitmachboxParticipation.create!(
        projekt_phase: @projekt_phase, user: @user, survey_version_id: @survey_version_id
      )
    rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
      nil
    end

    def client
      @client ||= Mitmachbox::Client.new(anonymous: true)
    end
end
