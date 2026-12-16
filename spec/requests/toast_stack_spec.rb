require "rails_helper"

# The messages at the top right (layouts/_toast_stack). Every kind leaves by itself;
# warnings and errors stay longer and are still announced at once.
describe "Toast stack", type: :request do
  def toasts
    Nokogiri::HTML(response.body).css(".js-toast-stack .js-flash-message")
  end

  it "shows an error that leaves by itself after eight seconds and is announced at once" do
    get account_path
    follow_redirect!

    expect(toasts.size).to eq 1

    toast = toasts.first

    expect(toast["class"]).to include("toast--alert")
    expect(toast["data-autodismiss"]).to eq "true"
    expect(toast["data-dismiss-after"]).to eq "8000"
    expect(toast["data-live"]).to eq "assertive"
    expect(toast.at_css(".toast__text").text).to eq I18n.t("devise.failure.unauthenticated")
  end

  it "shows a notice that leaves after five seconds and is announced politely" do
    sign_in(create(:user))

    delete destroy_user_session_path
    follow_redirect!

    expect(toasts.size).to eq 1

    toast = toasts.first

    expect(toast["class"]).to include("toast--success")
    expect(toast["data-autodismiss"]).to eq "true"
    expect(toast["data-dismiss-after"]).to eq "5000"
    expect(toast["data-live"]).to eq "polite"
  end

  it "gives every toast a named button to close it" do
    get account_path
    follow_redirect!

    button = toasts.first.at_css("button.js-toast-close")

    expect(button["type"]).to eq "button"
    expect(button["aria-label"]).to eq I18n.t("application.close")
  end
end
