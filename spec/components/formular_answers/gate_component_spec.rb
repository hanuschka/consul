require "rails_helper"

describe FormularAnswers::GateComponent, type: :component do
  let(:phase) { create(:formular_phase, active: true, start_date: 1.day.ago, end_date: 1.day.from_now) }
  let(:back) { CGI.escape("/#{phase.projekt.page.slug}?projekt_phase_id=#{phase.id}") }

  it "asks a visitor to sign in and leads back to the formular afterwards" do
    render_inline(described_class.new(phase, :not_logged_in))

    expect(page).to have_css(".formular-gate .list-empty--title",
                             exact_text: I18n.t("custom.formular_answer.gate.login.title"))
    expect(page).to have_css(".list-empty--text", exact_text: I18n.t("custom.formular_answer.gate.login.text"))
    expect(page).to have_css(".list-empty--icon .fas.fa-user")
    expect(page).to have_link(I18n.t("custom.formular_answer.gate.login.sign_in"),
                              class: %w[button js-auth-window],
                              href: "/users/sign_in?intended_path=#{CGI.escape(back)}")
    expect(page).to have_link(I18n.t("custom.formular_answer.gate.login.sign_up"),
                              href: "/users/sign_up?intended_path=#{CGI.escape(back)}")
    expect(page).to have_no_link(I18n.t("custom.formular_answer.gate.login.guest"))
  end

  it "offers the way in as a guest with one click, without the window, where guests may take part" do
    render_inline(described_class.new(phase, :guest_not_logged_in))

    link = page.find_link(I18n.t("custom.formular_answer.gate.login.guest"))
    expect(link[:class].split).to match_array %w[button hollow]
    expect(link[:rel]).to eq "nofollow"
  end

  it "says that somebody has already taken part, with the sentence of the phase below" do
    render_inline(described_class.new(phase, :submissions_limit_reached))

    expect(page).to have_css(".list-empty--title", exact_text: I18n.t("custom.formular_answer.gate.done.title"))
    expect(page).to have_css(".list-empty--text", exact_text: I18n.t(
      "custom.projekt_phases.permission_problem.new_button_component.formular_phase.submissions_limit_reached"
    ))
    expect(page).to have_css(".list-empty--icon .fas.fa-check")
    expect(page).to have_no_css(".formular-gate--buttons")
  end

  it "takes the sentence of an ended phase as the title" do
    render_inline(described_class.new(phase, :phase_expired))

    expect(page).to have_css(".list-empty--title", exact_text: I18n.t(
      "custom.projekt_phases.permission_problem.new_button_component.shared.phase_expired"
    ))
    expect(page).to have_no_css(".list-empty--text")
    expect(page).to have_css(".list-empty--icon .fas.fa-calendar-alt")
  end

  it "puts a general title in front of any other reason" do
    render_inline(described_class.new(phase, :only_admins))

    expect(page).to have_css(".list-empty--title", exact_text: I18n.t("custom.formular_answer.gate.other.title"))
    expect(page).to have_css(".list-empty--text")
    expect(page).to have_css(".list-empty--icon .fas.fa-lock")
  end

  it "shows nothing where nothing stands in the way" do
    render_inline(described_class.new(phase, nil))

    expect(page).to have_no_css(".formular-gate")
  end
end
