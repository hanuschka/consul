require "rails_helper"

RSpec::Matchers.define_negated_matcher :not_have_enqueued_mail, :have_enqueued_mail

describe "Emails about an accessibility report", type: :request do
  include ActiveJob::TestHelper

  let!(:barrier_page) do
    SiteCustomization::Page.create!(slug: "accessibility_report", footer_key: "accessibility_report",
                                    status: "published", title: "Barriere melden")
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    Setting["accessibility_report.recipient_email"] = "barrieren@stadt.example"
  end

  def submit(attributes)
    post accessibility_reports_path, params: { accessibility_report: attributes }
  end

  it "sends the report and the confirmation to the reporter's address" do
    expect { submit(description: "Kontrast zu gering", email: "anna@example.org") }
      .to have_enqueued_mail(AccessibilityReportMailer, :report_submitted)
      .with(hash_including("description" => "Kontrast zu gering", "email" => "anna@example.org"))
      .and have_enqueued_mail(AccessibilityReportMailer, :confirmation)
      .with("anna@example.org", I18n.locale.to_s)

    expect(response).to redirect_to(page_path(barrier_page.slug))
  end

  it "sends neither email when the hidden field is filled in" do
    expect { submit(description: "Werbung", email: "bot@example.org", subtitle: "Buy now") }
      .not_to have_enqueued_mail(AccessibilityReportMailer)

    expect(response).to have_http_status(:ok)
  end

  it "sends neither email for a report with an address that is not one" do
    expect { submit(description: "Kontrast zu gering", email: "keine-adresse") }
      .not_to have_enqueued_mail(AccessibilityReportMailer)

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it "sends neither email while the page is not published" do
    barrier_page.update!(status: "draft")

    expect do
      expect { submit(description: "Kontrast zu gering", email: "anna@example.org") }
        .to raise_error(ActiveRecord::RecordNotFound)
    end.not_to have_enqueued_mail(AccessibilityReportMailer)
  end

  it "takes a report from an administrator while the page is not published" do
    barrier_page.update!(status: "draft")
    login_as(create(:administrator).user)

    expect { submit(description: "Kontrast zu gering") }
      .to have_enqueued_mail(AccessibilityReportMailer, :report_submitted)
      .and not_have_enqueued_mail(AccessibilityReportMailer, :confirmation)

    expect(response).to redirect_to(page_path(barrier_page.slug))
  end
end
