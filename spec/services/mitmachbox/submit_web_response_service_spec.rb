require "rails_helper"

describe Mitmachbox::SubmitWebResponseService do
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:user) { create(:user) }
  let(:answers) { [{ question_id: 1, option_id: 2 }] }
  let(:responses) { instance_double(Mitmachbox::Resources::Responses) }
  let(:client) { instance_double(Mitmachbox::Client, responses: responses) }

  before do
    allow(Mitmachbox::Client).to receive(:new).with(anonymous: true).and_return(client)
  end

  def submit(version_id: 42, access_code: nil, protection: "confirmation", language: nil, client_digest: nil)
    Mitmachbox::SubmitWebResponseService.call(projekt_phase: projekt_phase, user: user,
                         survey_version_id: version_id, answers: answers, access_code: access_code,
                         duplicate_protection: protection, language: language, client_digest: client_digest)
  end

  def foreign_project
    Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project")
  end

  it "submits an anonymous participant key derived from the user and version" do
    expected_key = Mitmachbox.participant_key(user_id: user.id, survey_version_id: 42)

    expect(responses).to receive(:create).with(
      projekt_phase.mitmachbox_survey_id,
      participant_key: expected_key,
      survey_version_id: 42,
      answers: answers,
      confirmation: "consul_account",
      access_code: nil,
      language: nil,
      client_digest: nil
    ).and_return("status" => "created", "id" => 9)

    expect(submit).to eq("created")
  end

  it "sends the language the form was shown in" do
    expect(responses).to receive(:create)
      .with(anything, hash_including(language: "tr"))
      .and_return("status" => "created")

    submit(language: "tr")
  end

  it "sends the digest of connection and browser" do
    expect(responses).to receive(:create)
      .with(anything, hash_including(client_digest: "d" * 32))
      .and_return("status" => "created")

    submit(client_digest: "d" * 32)
  end

  context "with a free-text answer" do
    let(:answers) { [{ question_id: 1, option_id: 2, text: "Mehr Sitzplätze" }] }

    it "sends the text with its option" do
      expect(responses).to receive(:create)
        .with(anything, hash_including(answers: [{ question_id: 1, option_id: 2, text: "Mehr Sitzplätze" }]))
        .and_return("status" => "created")

      submit
    end
  end

  %w[open codes].each do |protection|
    it "sends no confirmation under #{protection} protection" do
      expect(responses).to receive(:create)
        .with(anything, hash_including(confirmation: nil))
        .and_return("status" => "created")

      submit(protection: protection)
    end
  end

  it "sends no confirmation when the protection is unknown" do
    expect(responses).to receive(:create)
      .with(anything, hash_including(confirmation: nil))
      .and_return("status" => "created")

    submit(protection: nil)
  end

  context "when the platform refuses the confirmation as foreign_project" do
    it "retries once without the confirmation and records the participation" do
      expect(responses).to receive(:create)
        .with(anything, hash_including(confirmation: "consul_account")).ordered.and_raise(foreign_project)
      expect(responses).to receive(:create)
        .with(anything, hash_including(confirmation: nil)).ordered.and_return("status" => "created")

      expect(submit).to eq("created")
      expect(MitmachboxParticipation.count).to eq(1)
    end

    it "answers not_counted when the platform keeps the plain answer out of the figures" do
      expect(responses).to receive(:create)
        .with(anything, hash_including(confirmation: "consul_account")).ordered.and_raise(foreign_project)
      expect(responses).to receive(:create)
        .with(anything, hash_including(confirmation: nil)).ordered
        .and_return("status" => "created", "counted" => false)

      expect(submit).to eq("not_counted")
      expect(MitmachboxParticipation.count).to eq(1)
    end

    it "answers created when the plain answer counts there too" do
      allow(responses).to receive(:create)
        .with(anything, hash_including(confirmation: "consul_account")).and_raise(foreign_project)
      allow(responses).to receive(:create)
        .with(anything, hash_including(confirmation: nil))
        .and_return("status" => "created", "counted" => true)

      expect(submit).to eq("created")
    end

    it "gives up when the retry is refused as well" do
      allow(responses).to receive(:create).and_raise(foreign_project)

      expect { submit }.to raise_error(Mitmachbox::ForbiddenError)
      expect(responses).to have_received(:create).twice
      expect(MitmachboxParticipation.count).to eq(0)
    end

    it "does not retry when an access code was sent" do
      allow(responses).to receive(:create).and_raise(foreign_project)

      expect { submit(access_code: "12345123") }.to raise_error(Mitmachbox::ForbiddenError)
      expect(responses).to have_received(:create).once
    end

    it "does not retry when no confirmation was sent" do
      allow(responses).to receive(:create).and_raise(foreign_project)

      expect { submit(protection: "open") }.to raise_error(Mitmachbox::ForbiddenError)
      expect(responses).to have_received(:create).once
    end
  end

  it "answers created for an answer sent unconfirmed from the start, whatever the platform counts" do
    allow(Mitmachbox::ConfirmationFor).to receive(:call).and_return(nil)
    allow(responses).to receive(:create).and_return("status" => "created", "counted" => false)

    expect(submit).to eq("created")
  end

  it "vouches for a verified user as consul_verified" do
    user.update!(verified_at: Time.current)
    expect(responses).to receive(:create)
      .with(anything, hash_including(confirmation: "consul_verified"))
      .and_return("status" => "created")

    submit
  end

  it "sends no confirmation for a guest" do
    user.update!(guest: true)
    expect(responses).to receive(:create)
      .with(anything, hash_including(confirmation: nil))
      .and_return("status" => "created")

    submit
  end

  it "passes the access code on" do
    expect(responses).to receive(:create)
      .with(anything, hash_including(access_code: "12345123"))
      .and_return("status" => "created")

    submit(access_code: "12345123")
  end

  it "records nothing locally when the platform refuses the access code" do
    allow(responses).to receive(:create)
      .and_raise(Mitmachbox::ValidationError.new(http_status: 422, api_code: "access_code_invalid"))

    expect { submit(access_code: "11111111") }.to raise_error(Mitmachbox::ValidationError)
    expect(MitmachboxParticipation.count).to eq(0)
  end

  context "when the platform answers a code with a duplicate" do
    before { allow(responses).to receive(:create).and_return("status" => "duplicate", "id" => 9) }

    it "treats the code as spent: raises access_code_used and records nothing" do
      expect { submit(access_code: "12345123", protection: "codes") }
        .to raise_error(Mitmachbox::ValidationError) { |error| expect(error.api_code).to eq("access_code_used") }
      expect(MitmachboxParticipation.count).to eq(0)
    end
  end

  it "still records a duplicate without a code as the participant's earlier answer" do
    allow(responses).to receive(:create).and_return("status" => "duplicate", "id" => 9)

    expect(submit(protection: "open")).to eq("duplicate")
    expect(MitmachboxParticipation.count).to eq(1)
  end

  it "records the participation locally" do
    allow(responses).to receive(:create).and_return("status" => "created", "id" => 9)

    expect { submit }.to change(MitmachboxParticipation, :count).by(1)

    participation = MitmachboxParticipation.last
    expect(participation.projekt_phase).to eq(projekt_phase)
    expect(participation.user).to eq(user)
    expect(participation.survey_version_id).to eq(42)
  end

  it "does not record a second participation for the same version" do
    allow(responses).to receive(:create).and_return("status" => "created", "id" => 9)
    submit

    expect { submit }.not_to change(MitmachboxParticipation, :count)
  end

  it "records a fresh participation once a new version is published" do
    allow(responses).to receive(:create).and_return("status" => "created", "id" => 9)
    submit

    expect { submit(version_id: 43) }.to change(MitmachboxParticipation, :count).by(1)
  end

  it "does not record participation when the remote call fails" do
    allow(responses).to receive(:create).and_raise(Mitmachbox::Error, "boom")

    expect { submit }.to raise_error(Mitmachbox::Error)
    expect(MitmachboxParticipation.count).to eq(0)
  end
end
