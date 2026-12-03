require "rails_helper"

# The switch "notify the officer about new comments" on the public page of an Anliegen. Switching it
# on sends NotificationServiceMailer#new_comments_for_deficiency_report right away (deliver_now)
# about the latest comments; the daily run in config/schedule.rb sends the later ones.
describe "Anliegen new comments email from the public page", type: :request do
  let(:admin) { create(:administrator).user }
  let(:officer) { create(:deficiency_report_officer) }
  let(:report) { create(:deficiency_report, title: "Broken bench in the park") }
  let(:group) { create(:deficiency_report_officer_group, default_email: "team@example.org") }

  before do
    set_setting("feature.deficiency_reports", true)
    ActionMailer::Base.deliveries.clear
  end

  def switch(value)
    patch notify_officer_about_new_comments_deficiency_report_path(report),
          params: { deficiency_report: { notify_officer_about_new_comments: value }}, xhr: true
  end

  # Only this mail is delivered right away in these examples; everything else is queued.
  def new_comments_for_deficiency_report_recipients
    ActionMailer::Base.deliveries.each do |mail|
      expect(mail.subject).to include("Broken bench in the park")
    end

    ActionMailer::Base.deliveries.flat_map(&:to)
  end

  def add_group_member
    create(:deficiency_report_officer_group_assignment, officer: officer, officer_group: group)
  end

  context "as an administrator" do
    before do
      create(:comment, commentable: report)
      login_as(admin)
    end

    it "mails the responsible officer when the switch is turned on" do
      report.update!(responsible: officer)

      switch("1")

      expect(new_comments_for_deficiency_report_recipients).to eq [officer.email]
      expect(report.reload.notify_officer_about_new_comments).to be true
      expect(report.notified_officer_about_new_comments_datetime).to be_present
    end

    it "mails the group address and every member of a responsible group" do
      add_group_member
      report.update!(responsible: group)

      switch("1")

      expect(new_comments_for_deficiency_report_recipients).to match_array ["team@example.org", officer.email]
    end

    it "mails only the group address when groups are only used for assignment" do
      set_setting("deficiency_reports.officer_groups_only_for_assignment", true)
      add_group_member
      report.update!(responsible: group)

      switch("1")

      expect(new_comments_for_deficiency_report_recipients).to eq ["team@example.org"]
    end

    it "mails only the members of a responsible group without a group address" do
      group.update!(default_email: "")
      add_group_member
      report.update!(responsible: group)

      switch("1")

      expect(new_comments_for_deficiency_report_recipients).to eq [officer.email]
    end

    it "mails nobody when the switch is turned off" do
      report.update!(responsible: officer, notify_officer_about_new_comments: true,
                     notified_officer_about_new_comments_datetime: 1.day.ago)

      switch("0")

      expect(new_comments_for_deficiency_report_recipients).to be_empty
      expect(report.reload.notify_officer_about_new_comments).to be false
      expect(report.notified_officer_about_new_comments_datetime).to be_nil
    end

    it "mails nobody and keeps the switch off when nobody is responsible" do
      switch("1")

      expect(response).to be_successful
      expect(new_comments_for_deficiency_report_recipients).to be_empty
      expect(report.reload.notify_officer_about_new_comments).to be false
    end
  end

  it "mails nobody when the Anliegen has no comments yet, but turns the switch on" do
    report.update!(responsible: officer)
    login_as(admin)

    switch("1")

    expect(new_comments_for_deficiency_report_recipients).to be_empty
    expect(report.reload.notify_officer_about_new_comments).to be true
  end

  # pins today's behaviour: the public form accepts the switch on create, without the time the daily
  # run needs (custom/deficiency_reports_controller.rb:218); such an Anliegen makes that run fail
  it "lets a citizen turn the switch on while submitting, without a time and without an email" do
    set_setting("deficiency_reports.show_create_report_button", true)
    allow(Geocoder).to receive(:search).and_return([])
    create(:deficiency_report_status)
    login_as(create(:user))

    post deficiency_reports_path, params: {
      deficiency_report: {
        deficiency_report_category_id: create(:deficiency_report_category, default_responsible: officer).id,
        resource_terms: "1",
        notify_officer_about_new_comments: "1",
        translations_attributes: {
          "0" => { locale: "en", title: "Broken bench in the park", description: "Wobbly." }
        },
        map_location_attributes: {
          latitude: 50.7956, longitude: 7.2044, zoom: 12, rendering_library: "leaflet"
        }
      }
    }

    created = DeficiencyReport.last
    expect(created.notify_officer_about_new_comments).to be true
    expect(created.notified_officer_about_new_comments_datetime).to be_nil
    expect(new_comments_for_deficiency_report_recipients).to be_empty
  end

  it "mails nothing and keeps the switch off for a citizen" do
    create(:comment, commentable: report)
    report.update!(responsible: officer)
    login_as(create(:user))

    switch("1")

    expect(new_comments_for_deficiency_report_recipients).to be_empty
    expect(report.reload.notify_officer_about_new_comments).to be false
  end
end
