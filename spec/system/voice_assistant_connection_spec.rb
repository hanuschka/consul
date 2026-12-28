require "rails_helper"

# The default headless Chrome hides local addresses behind ".local" names it
# cannot resolve, so two peers in one page never connect; this one shows them.
Capybara.register_driver :headless_chrome_local_webrtc do |app|
  options = Selenium::WebDriver::Options.chrome
  options.add_argument("--headless=new")
  options.add_argument("--no-sandbox")
  options.add_argument("--disable-dev-shm-usage")
  options.add_argument("--window-size=1200,800")
  options.add_argument("--disable-features=WebRtcHideLocalIpsWithMdns")
  options.add_argument("--allow-loopback-in-peer-connection")

  Capybara::Selenium::Driver.new(app, browser: :chrome, options: options)
end

# The browser side of the voice connection is stubbed in the page: a silent
# microphone stream, and a request to the voice service that never answers, as
# behind a network that blocks it.
describe "Voice assistant connection", type: :system do
  let(:user) { create(:user) }
  let(:timeout_seconds) { 1 }
  let(:connection_failed_message) { I18n.t("custom.voice_assistant.connection_failed") }
  let(:microphone_failed_message) { I18n.t("custom.voice_assistant.microphone_failed") }
  let(:connecting_label) { I18n.t("custom.voice_assistant.starting") }

  # The form's editor reads the CSRF meta tag on load; without it the page
  # scripts stop before the voice assistant is set up.
  around do |example|
    ActionController::Base.allow_forgery_protection = true
    example.run
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  before do
    driven_by :headless_chrome_local_webrtc
    set_setting("process.deficiency_reports", "active")
    set_setting("deficiency_reports.voice_assistant", true)
    allow(Ai::Settings).to receive(:ai_available?).and_return(true)
    stub_const("Dt::VoiceAssistantComponent::CONNECT_TIMEOUT_SECONDS", timeout_seconds)
    allow(VoiceAssistant::CreateSessionServiceV2).to receive(:call).and_return(
      double(parsed_response: { "ephemeral_key" => "ek_test", "model" => "gpt-realtime" }, code: 200)
    )
    login_as(user)

    visit new_deficiency_report_path
    block_voice_service
  end

  it "ends the attempt after the timeout, releases the microphone, points to typing and starts again" do
    allow_microphone
    start_voice_assistant

    expect(page).to have_content(connection_failed_message)
    expect(page).to have_no_content(connecting_label)
    expect(microphone_released?).to be true
    expect(page).to have_button(I18n.t("custom.voice_assistant.mic_start"), focused: true)

    find(".js-va-start").click

    expect(page).to have_content(connecting_label)
    expect(page).to have_no_content(connection_failed_message)
    expect(page).to have_content(connection_failed_message)
    expect(microphone_requests).to eq 2
    expect(microphone_released?).to be true
  end

  it "does not count the time spent on the microphone permission prompt" do
    hold_microphone_prompt
    start_voice_assistant
    sleep timeout_seconds + 0.5

    expect(page).to have_content(connecting_label)
    expect(page).to have_no_content(connection_failed_message)

    execute_script("window.voiceAssistantSpec.allowMicrophone()")

    expect(page).to have_content(connection_failed_message)
    expect(microphone_released?).to be true
  end

  it "shows the microphone message when the microphone is denied, and starts again" do
    deny_microphone
    start_voice_assistant

    expect(page).to have_content(microphone_failed_message)
    expect(page).to have_no_content(connection_failed_message)

    find(".js-va-start").click

    expect(page).to have_content(microphone_failed_message)
    expect(microphone_requests).to eq 2
  end

  context "with a voice service that answers" do
    let(:timeout_seconds) { 10 }

    it "releases the microphone quietly when a running conversation drops" do
      allow_microphone
      answer_with_local_voice_service
      start_voice_assistant

      expect(page).to have_content(I18n.t("custom.voice_assistant.listening"))

      execute_script("window.voiceAssistantSpec.voiceService.close()")

      expect(page).to have_button(I18n.t("custom.voice_assistant.mic_start"))
      expect(page).to have_no_content(connection_failed_message)
      expect(microphone_released?).to be true
    end
  end

  def start_voice_assistant
    find(".js-va-toggle").click
  end

  def block_voice_service
    execute_script(<<~JS)
      window.voiceAssistantSpec = { microphoneRequests: 0, tracks: [] };

      const nativeFetch = window.fetch;

      window.fetch = function(url) {
        if (String(url).indexOf("api.openai.com") !== -1) {
          return new Promise(function() {});
        }

        return nativeFetch.apply(this, arguments);
      };

      window.voiceAssistantSpec.silentStream = function() {
        const stream = new AudioContext().createMediaStreamDestination().stream;

        window.voiceAssistantSpec.tracks.push(...stream.getTracks());

        return stream;
      };
    JS
  end

  # A second peer in the page stands in for the voice service: it answers the
  # offer, so the conversation really runs until the spec closes that peer.
  def answer_with_local_voice_service
    execute_script(<<~JS)
      const blockedFetch = window.fetch;

      window.fetch = function(url, options) {
        if (String(url).indexOf("api.openai.com") === -1) {
          return blockedFetch.apply(this, arguments);
        }

        const voiceService = new RTCPeerConnection();

        window.voiceAssistantSpec.voiceService = voiceService;

        return voiceService
          .setRemoteDescription({ type: "offer", sdp: options.body.get("sdp") })
          .then(function() { return voiceService.createAnswer(); })
          .then(function(answer) { return voiceService.setLocalDescription(answer); })
          .then(function() {
            return new Promise(function(resolve) {
              if (voiceService.iceGatheringState === "complete") { return resolve(); }

              voiceService.addEventListener("icegatheringstatechange", function() {
                if (voiceService.iceGatheringState === "complete") { resolve(); }
              });
            });
          })
          .then(function() {
            return new Response(voiceService.localDescription.sdp, { status: 201 });
          });
      };
    JS
  end

  def allow_microphone
    execute_script(<<~JS)
      navigator.mediaDevices.getUserMedia = function() {
        window.voiceAssistantSpec.microphoneRequests += 1;

        return Promise.resolve(window.voiceAssistantSpec.silentStream());
      };
    JS
  end

  def deny_microphone
    execute_script(<<~JS)
      navigator.mediaDevices.getUserMedia = function() {
        window.voiceAssistantSpec.microphoneRequests += 1;

        return Promise.reject(new DOMException("Permission denied", "NotAllowedError"));
      };
    JS
  end

  def hold_microphone_prompt
    execute_script(<<~JS)
      navigator.mediaDevices.getUserMedia = function() {
        window.voiceAssistantSpec.microphoneRequests += 1;

        return new Promise(function(resolve) {
          window.voiceAssistantSpec.allowMicrophone = function() {
            resolve(window.voiceAssistantSpec.silentStream());
          };
        });
      };
    JS
  end

  def microphone_requests
    evaluate_script("window.voiceAssistantSpec.microphoneRequests")
  end

  def microphone_released?
    evaluate_script(<<~JS)
      window.voiceAssistantSpec.tracks.length > 0 &&
        window.voiceAssistantSpec.tracks.every(function(track) { return track.readyState === "ended"; })
    JS
  end
end
