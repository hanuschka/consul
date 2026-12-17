require "rails_helper"

# The notice of the administration over the page (Shared::ModalNotificationComponent): the
# window of the new design, wider for its content, opened once per person and session by
# modal_notification.js.
describe "The notice window of the administration" do
  def page
    Capybara.string(response.body)
  end

  # No period: shown from the moment it is saved, without an end.
  let!(:notice) do
    ModalNotification.create!(
      title: "Bürgerhaushalt 2027",
      html_content: "<h2>Bürgerhaushalt startet</h2><p>Ab Januar.</p>"
    )
  end

  it "is a window with a close button, the title and the content of the administration" do
    cookies[:klaro] = "{}"

    get root_path

    window = page.find("dialog#currentModalNotification.dt-poll-gate.-notice.js-dt-window", visible: :all)
    expect(window["data-modal-notification-id"]).to eq notice.id.to_s
    expect(window).to have_css("h2##{window["aria-labelledby"]}", text: "Bürgerhaushalt 2027", visible: :all)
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
