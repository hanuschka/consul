require "rails_helper"

# The public profile (/users/<id>) is one column: the head with the name, the one mark
# others may see and the contact, below it the activity or a quiet card when it is private.
describe "Public profile", type: :request do
  let(:person) { create(:user, :verified, username: "Berta Beispiel") }
  let(:visitor) { create(:user) }

  before do
    person.update_columns(public_activity: true, email_on_direct_message: true)
    visitor.update_columns(email_on_direct_message: true)
    Setting["extra_fields.verification.show_data_completeness_status"] = true
    Setting["extra_fields.verification.show_verification_status"] = true
  end

  def page
    Nokogiri::HTML(response.body)
  end

  def marks
    page.css(".users-profile-banner--states > li").map { |li| li.text.squish }
  end

  def contact
    page.at_css(".users-profile-banner--contact")
  end

  def activity
    page.at_css(".new-public-activity")
  end

  it "is one column without a sidebar and without callouts" do
    get user_path(person)

    expect(response).to have_http_status(:ok)
    expect(page.at_css("main .full-width-column .users-profile-banner")).to be_present
    expect(page.css("main .sidebar")).to be_empty
    expect(page.css("main .callout")).to be_empty
  end

  describe "the marks" do
    it "shows others only that the account is verified, never what data is missing" do
      get user_path(person)

      expect(marks).to eq([I18n.t("account.show.verified_account")])
      expect(page.css(".users-profile-banner--states a")).to be_empty
    end

    it "shows no mark for an account that is not verified" do
      person.update_columns(verified_at: nil)

      get user_path(person)

      expect(page.at_css(".users-profile-banner--states")).to be_nil
    end

    it "shows no mark when the setting hides the verification state" do
      Setting["extra_fields.verification.show_verification_status"] = nil

      get user_path(person)

      expect(page.at_css(".users-profile-banner--states")).to be_nil
    end

    it "keeps both marks on the own account" do
      sign_in(person)

      get account_path

      expect(marks.size).to eq(2)
      expect(marks.last).to eq(I18n.t("account.show.verified_account"))
      expect(contact).to be_nil
    end
  end

  describe "the contact in the head" do
    it "is a button to a private message when the person accepts them" do
      sign_in(visitor)

      get user_path(person)

      link = contact.at_css("a.users-profile-banner--contact-button")
      expect(link["href"]).to eq(new_user_direct_message_path(person))
      expect(link.text.strip).to eq(I18n.t("users.show.send_private_message"))
      expect(contact.css(".users-profile-banner--contact-note")).to be_empty
    end

    it "offers the button to a guest as well" do
      get user_path(person)

      expect(contact.at_css("a")["href"]).to eq(new_user_direct_message_path(person))
    end

    it "is one line without a link when the person accepts none" do
      person.update_columns(email_on_direct_message: false)
      sign_in(visitor)

      get user_path(person)

      expect(contact.at_css(".users-profile-banner--contact-note").text.strip).to eq(I18n.t("users.show.no_private_messages"))
      expect(contact.css("a")).to be_empty
    end

    it "leads to the switch in the settings when the visitor accepts none" do
      visitor.update_columns(email_on_direct_message: false)
      sign_in(visitor)

      get user_path(person)

      target = account_path(view: "settings", anchor: "switch_email_on_direct_message")
      expect(contact.css("a").map { |a| a["href"] }).to eq([target])
      expect(contact.at_css(".users-profile-banner--contact-button")).to be_nil

      get account_path(view: "settings")

      row = page.at_css("#switch_email_on_direct_message")
      expect(row.css("input.js-livesubmit-checkbox-value").map { |input| input["name"] }).to eq(["account[email_on_direct_message]"])
    end

    it "shows the e-mail address to an administrator only" do
      sign_in(visitor)
      get user_path(person)
      expect(response.body).not_to include(person.email)

      sign_in(create(:administrator).user)
      get user_path(person)
      expect(contact.at_css(".users-profile-banner--contact-note.-email").text.strip).to eq(person.email)
    end
  end

  describe "the activity" do
    it "is a quiet card when the person keeps it private" do
      person.update_columns(public_activity: false)
      create(:comment, user: person)

      get user_path(person)

      expect(activity.at_css("h2.resources-list--title").text.strip).to eq(I18n.t("custom.users.activity_of", name: "Berta Beispiel"))
      expect(activity.at_css(".list-empty--title").text.strip).to eq(
        I18n.t("custom.empty_states.kinds.private_activity.title")
      )
      expect(activity.at_css(".list-empty--text").text.strip).to eq(I18n.t("users.show.private_activity"))
      expect(activity.css(".user-comment, .callout")).to be_empty
    end

    it "stays visible to an administrator when it is private" do
      person.update_columns(public_activity: false)
      create(:comment, user: person)
      sign_in(create(:administrator).user)

      get user_path(person)

      expect(activity.css(".js-studio-hide-on-preview .user-comment").size).to eq(1)
      expect(activity.css(".js-studio-hide-on-preview .list-empty")).to be_empty
      # The user view of the admin bar shows the card a citizen sees instead.
      expect(activity.css(".js-studio-show-on-preview .list-empty")).not_to be_empty
    end

    it "shows a comment as a tile with its day, its words and a link to the entry at the comment" do
      proposal = create(:proposal, title: "More shade at the playground")
      comment = create(:comment, user: person, commentable: proposal, body: "We look at it next week.")

      get user_path(person)

      tile = activity.at_css("ul.user-comments > li.user-comment")
      date = tile.at_css(".user-comment--meta time")
      expect(date["datetime"]).to eq(comment.created_at.iso8601)
      expect(date.text.strip).to eq(I18n.l(comment.created_at, format: :date_only))
      expect(tile.at_css(".user-comment--meta").text).to include(Comment.model_name.human)
      expect(tile.at_css(".user-comment--text").text.strip).to eq("We look at it next week.")
      expect(tile.at_css(".user-comment--context").text).to include(Proposal.model_name.human)

      link = tile.at_css("a.user-comment--link")
      expect(link["href"]).to eq(proposal_path(proposal, anchor: "comment_#{comment.id}"))
      expect(link.text.strip).to eq("More shade at the playground")
      expect(response.body).not_to include(comment_path(comment))
    end

    it "names the project of the entry in the foot of the tile" do
      proposal = create(:proposal)
      skip "a proposal of this factory has no project" if proposal.try(:projekt).blank?
      create(:comment, user: person, commentable: proposal)

      get user_path(person)

      expect(activity.at_css(".user-comment--context").text.strip)
        .to eq("#{Proposal.model_name.human} · #{proposal.projekt.name}")
    end

    it "leaves the link away when the entry is hidden" do
      proposal = create(:proposal, title: "Gone")
      create(:comment, user: person, commentable: proposal)
      proposal.hide

      get user_path(person)

      tile = activity.at_css(".user-comment")
      expect(tile.css("a")).to be_empty
      expect(tile.at_css(".user-comment--gone").text.squish).to include(I18n.t("users.show.deleted_proposal"))
    end
  end

  it "gives the title picture an empty alternative text" do
    person.background_image.attach(
      io: file_fixture("clippy.jpg").open, filename: "clippy.jpg", content_type: "image/jpeg"
    )

    get user_path(person)

    expect(page.css(".users-profile-banner--background-image img").map { |img| img["alt"] }).to eq([""])
  end
end
