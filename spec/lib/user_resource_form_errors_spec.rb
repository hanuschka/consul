require "rails_helper"

describe UserResourceFormErrors do
  def sentence(key, **options)
    I18n.t("custom.user_resources.sheet.errors.#{key}", **options)
  end

  def errors_of(proposal)
    proposal.valid?

    UserResourceFormErrors.new(proposal).to_h
  end

  it "returns nothing for a contribution without errors" do
    expect(errors_of(build(:proposal))).to eq({})
  end

  it "gives every field of the form its own sentence" do
    errors = errors_of(build(:proposal, title: "", description: "", resource_terms: "0"))

    expect(errors).to eq(
      title: sentence(:title_blank),
      description: sentence(:description_blank),
      terms: sentence(:terms_accepted)
    )
  end

  it "says how long a title has to be" do
    errors = errors_of(build(:proposal, title: "abc"))

    expect(errors).to eq(title: sentence(:title_too_short, count: 4))
  end

  it "asks for a title instead of a longer one when the title is empty" do
    proposal = build(:proposal)
    proposal.errors.add(:title, :too_short, count: 4)
    proposal.errors.add(:title, :blank)

    expect(UserResourceFormErrors.new(proposal).to_h).to eq(title: sentence(:title_blank))
  end

  it "asks for a title when a model only checks the length and the title is empty" do
    proposal = build(:proposal, title: "")
    proposal.errors.add(:title, :too_short, count: 4)

    expect(UserResourceFormErrors.new(proposal).to_h).to eq(title: sentence(:title_blank))
  end

  it "asks a report for its category and its place" do
    Setting["deficiency_reports.map_location_required"] = true
    report = build(:deficiency_report, category: nil)
    report.map_location = nil

    expect(errors_of(report)).to eq(category: sentence(:category_blank), map: sentence(:map_blank))
  end

  it "says what is wrong with a link that leads to no video" do
    errors = errors_of(build(:proposal, video_url: "not a video"))

    expect(errors).to eq(video: sentence(:video_invalid))
  end

  it "keeps the model's message for an error that has no sentence of its own" do
    proposal = build(:proposal)
    proposal.errors.add(:video_url, :too_long, count: 5)

    expect(UserResourceFormErrors.new(proposal).to_h).to eq(video: proposal.errors[:video_url].first)
  end

  it "collects what belongs to no field of the form" do
    proposal = build(:proposal)
    proposal.errors.add(:base, "The phase has ended")

    expect(UserResourceFormErrors.new(proposal).to_h).to eq(general: "The phase has ended")
  end

  describe ".client_messages" do
    it "hands the browser the sentences it shows before the form is sent" do
      messages = UserResourceFormErrors.client_messages(title_min_length: 4)

      expect(messages).to include(
        title_blank: sentence(:title_blank),
        title_too_short: sentence(:title_too_short, count: 4),
        terms_accepted: sentence(:terms_accepted),
        category_blank: sentence(:category_blank),
        map_blank: sentence(:map_blank),
        video_invalid: sentence(:video_invalid),
        general: sentence(:general)
      )
    end
  end
end
