require "rails_helper"

# The notice of the administration over the page (Shared::ModalNotificationComponent): the
# window of the new design, wider for its content, opened once per person by
# modal_notification.js.
describe "The notice window of the administration" do
  def page
    Capybara.string(response.body)
  end

  let!(:notice) do
    ModalNotification.create!(active_from: 1.day.ago, active_to: 1.day.from_now,
                              html_content: "<h2>Bürgerhaushalt startet</h2><p>Ab Januar.</p>")
  end

  it "is a window with a close button and the content of the administration" do
    cookies[:klaro] = "{}"

    get root_path

    window = page.find("dialog#currentModalNotification.dt-poll-gate.-notice.js-dt-window", visible: :all)
    expect(window["data-modal-notification-id"]).to eq notice.id.to_s
    expect(window["aria-label"]).to eq I18n.t("custom.notices.window_label")
    expect(window).to have_css("button.dt-poll-gate--close.js-dt-window-close" \
                               "[aria-label='#{I18n.t("custom.polls.detail.gate.close")}']", visible: :all)
    expect(window).to have_css(".dt-poll-gate--content h2", text: "Bürgerhaushalt startet", visible: :all)
    expect(window).to have_css(".dt-poll-gate--content p", text: "Ab Januar.", visible: :all)
    expect(page).to have_no_css(".reveal#currentModalNotification", visible: :all)
  end

  it "waits for the cookie consent" do
    get root_path

    expect(page).to have_no_css("#currentModalNotification", visible: :all)
  end
end
