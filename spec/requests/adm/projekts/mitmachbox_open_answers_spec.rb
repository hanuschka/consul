require "rails_helper"

# The free texts ("eigene Antworten") of a Mitmachbox phase's results tab:
# listed per question in a lazy frame, hidden, shown and deleted by an editor,
# and exported as CSV. The texts are citizen input: always escaped, never
# cached, never in a flash, a URL or a DOM id.
describe "Adm Mitmachbox free texts", type: :request do
  let(:admin) { create(:administrator).user.tap { |user| user.update_column(:locale, "de") } }
  let(:projekt_phase) { create(:mitmachbox_phase) }
  let(:survey_id) { projekt_phase.mitmachbox_survey_id }
  let(:index_path) { adm_projekts_phase_mitmachbox_open_answers_path(projekt_phase) }
  let(:export_path) { export_adm_projekts_phase_mitmachbox_open_answers_path(projekt_phase) }
  let(:tab_path) { mitmachbox_results_adm_projekts_phase_path(projekt_phase) }
  let(:stream_headers) { { "Accept" => "text/vnd.turbo-stream.html, text/html, application/xhtml+xml" } }

  let(:visible_item) do
    { "id" => 501, "text" => "Mehr Bänke bitte", "source" => "device", "submitted_at" => "2026-11-26T09:30:00Z",
      "hidden" => false, "location" => "Rathaus" }
  end
  let(:hidden_item) do
    { "id" => 502, "text" => "Zu laut\nund zu dunkel", "source" => "web", "submitted_at" => "2026-07-01T10:05:00Z",
      "hidden" => true, "location" => nil }
  end
  let(:items) { [visible_item, hidden_item] }
  let(:listing) { { "items" => items, "total" => 2, "page" => 1 } }

  let(:open_answers) do
    instance_double(Mitmachbox::Resources::OpenAnswers,
                    list: listing, update: visible_item.merge("hidden" => true), delete: nil,
                    export_csv: "﻿Frage;Antwort\n".b)
  end
  let(:question) do
    { "id" => 12, "position" => 1, "prompt" => "Was fehlt?", "question_type" => "single_choice", "required" => false,
      "answered" => 40, "reached" => 40, "open_answer_count" => 2,
      "options" => [{ "id" => 121, "position" => 1, "label" => "Bänke", "open_answer" => false, "count" => 20,
                      "count_by_source" => { "device" => 20, "web" => 0 } },
                    { "id" => 122, "position" => 2, "label" => "Sonstiges", "open_answer" => true, "count" => 20,
                      "count_by_source" => { "device" => 10, "web" => 10 } }] }
  end
  let(:results) do
    { "version" => { "id" => 5, "version_number" => 2, "published_at" => "2026-11-20T08:00:00Z", "languages" => [] },
      "basis" => "all", "confirmation_counts" => { "all" => 40, "confirmed" => 0 },
      "responses_total" => 40, "responses_total_by_source" => { "device" => 30, "web" => 10 },
      "first_captured_at" => "2026-11-14T09:30:00Z", "last_captured_at" => "2026-11-27T13:10:00Z",
      "daily" => { "from" => "2026-11-14", "to" => "2026-11-27", "counts" => [0] * 14 },
      "hourly" => [], "channels" => [{ "source" => "web", "location" => nil, "devices" => [], "count" => 10 }],
      "languages" => [{ "language" => "de", "count" => 40 }], "questions" => [question],
      "live_now" => false, "live_from" => nil }
  end
  let(:results_resource) { instance_double(Mitmachbox::Resources::Results, find: results) }
  let(:suspicious_responses) do
    instance_double(Mitmachbox::Resources::SuspiciousResponses,
                    find: { "min_group" => 3, "series_gap_seconds" => 30, "extra_count" => 0, "groups" => [] })
  end
  let(:client) do
    instance_double(Mitmachbox::Client, open_answers: open_answers, results: results_resource,
                                        suspicious_responses: suspicious_responses)
  end

  before do
    allow_any_instance_of(ActionView::Base).to receive(:stylesheet_link_tag).and_return("".html_safe)
    allow_any_instance_of(ActionView::Base).to receive(:javascript_include_tag).and_return("".html_safe)
    allow(Mitmachbox).to receive(:configured?).and_return(true)
    allow(Mitmachbox::Client).to receive(:new).and_return(client)
    login_as(admin)
  end

  def t_oa(key, **options)
    I18n.t("adm.projekts.phases.mitmachbox_results.open_answers.#{key}", locale: :de, **options)
  end

  def t_err(key)
    I18n.t("adm.projekts.mitmachbox.errors.#{key}", locale: :de)
  end

  def page
    Capybara.string(response.body)
  end

  def list_answers(query = "question_id=12", headers: {})
    get "#{index_path}?#{query}", headers: headers
  end

  def stream_targets(action)
    page.all("turbo-stream[action='#{action}']", visible: :all).map { |stream| stream[:target] }
  end

  def stream_html(action, target)
    match = response.body.match(%r{<turbo-stream action="#{action}" target="#{Regexp.escape(target)}"><template>(.*?)</template></turbo-stream>}m)
    expect(match).to be_present, "no #{action} stream for #{target}"
    Capybara.string(match[1])
  end

  describe "index" do
    it "asks the platform for the question's page with the filter and always with hidden texts" do
      list_answers "question_id=12&channel=loc:Rathaus&language=de"

      expect(open_answers).to have_received(:list)
        .with(survey_id, question_id: 12, page: 1, source: "device", location: "Rathaus", language: "de",
                         include_hidden: true)
    end

    it "sends no filter keys without a filter and asks for the page in the URL" do
      list_answers "question_id=12&page=2"

      expect(open_answers).to have_received(:list).with(survey_id, question_id: 12, page: 2, include_hidden: true)
    end

    it "passes the web channel as source web and boxes without a place as an empty location" do
      list_answers "question_id=12&channel=web"
      expect(open_answers).to have_received(:list).with(survey_id, question_id: 12, page: 1, source: "web", include_hidden: true)

      list_answers "question_id=12&channel=#{CGI.escape('loc:')}"
      expect(open_answers).to have_received(:list)
        .with(survey_id, question_id: 12, page: 1, source: "device", location: "", include_hidden: true)
    end

    it "renders the question's frame with the title, both texts, the place and the Berlin time" do
      list_answers

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("turbo-frame#mitmachbox-open-answers-12")
      expect(page).to have_css("#mitmachbox-open-answers-12-list")
      expect(page).to have_text t_oa("title", n: 2)
      expect(page.find("#mitmachbox-open-answer-501")).to have_text "Mehr Bänke bitte"
      expect(page.find("#mitmachbox-open-answer-501")).to have_text "Rathaus · 26.11.2026 10:30"
      expect(page.find("#mitmachbox-open-answer-502")).to have_text "online · 01.07.2026 12:05"
    end

    it "names a box without a place and keeps the line breaks of a text" do
      list_answers
      expect(page.find("#mitmachbox-open-answer-502").find("[style*='pre-line']").native.inner_html).to include "Zu laut\nund zu dunkel"

      allow(open_answers).to receive(:list).and_return(listing.merge("items" => [visible_item.merge("location" => nil)]))
      list_answers
      expect(page.find("#mitmachbox-open-answer-501")).to have_text "#{t_oa('place_none')} · 26.11.2026 10:30"
    end

    it "marks the hidden text as hidden and offers to show it, the visible one to hide it" do
      list_answers

      hidden = page.find("#mitmachbox-open-answer-502")
      expect(hidden).to have_text "· #{t_oa('hidden_flag')}"
      expect(hidden).to have_button t_oa("show")
      expect(hidden).to have_no_button t_oa("hide")

      visible = page.find("#mitmachbox-open-answer-501")
      expect(visible).to have_no_text t_oa("hidden_flag")
      expect(visible).to have_button t_oa("hide")
    end

    it "wires hide, show and delete as button_to forms that carry the question and no text" do
      list_answers

      hide_form = page.find("#mitmachbox-open-answer-501 form[action='#{index_path}/501']", match: :first)
      expect(hide_form.find("input[name='_method']", visible: :all)[:value]).to eq "patch"
      expect(hide_form.find("input[name='hidden']", visible: :all)[:value]).to eq "true"
      expect(hide_form.find("input[name='question_id']", visible: :all)[:value]).to eq "12"

      show_form = page.find("#mitmachbox-open-answer-502 form[action='#{index_path}/502']", match: :first)
      expect(show_form.find("input[name='hidden']", visible: :all)[:value]).to eq "false"

      delete_form = page.find("#mitmachbox-open-answer-501 form[data-turbo-confirm='#{t_oa('delete_confirm')}']")
      expect(delete_form[:action]).to eq "#{index_path}/501"
      expect(delete_form.find("input[name='_method']", visible: :all)[:value]).to eq "delete"
      expect(delete_form.find("input[name='question_id']", visible: :all)[:value]).to eq "12"
      expect(delete_form).to have_button t_oa("delete")
    end

    it "renders an empty frame without a total" do
      allow(open_answers).to receive(:list).and_return("items" => [], "total" => 0, "page" => 1)

      list_answers

      expect(response).to have_http_status(:ok)
      frame = page.find("turbo-frame#mitmachbox-open-answers-12")
      expect(frame).to have_no_text t_oa("title", n: 0)
      expect(page).to have_no_css("#mitmachbox-open-answers-12-list")
      expect(page).to have_no_link t_oa("more")
    end

    it "offers more while the page does not reach the total, pointing to the next page with the filter" do
      allow(open_answers).to receive(:list).and_return("items" => items, "total" => 120, "page" => 1)

      list_answers "question_id=12&channel=web&language=de"

      more = page.find("#mitmachbox-open-answers-12-more")
      link = more.find_link(t_oa("more"))
      expect(link[:"data-turbo-stream"]).to eq "true"
      query = Rack::Utils.parse_query(URI.parse(link[:href]).query)
      expect(URI.parse(link[:href]).path).to eq index_path
      expect(query).to eq("question_id" => "12", "page" => "2", "channel" => "web", "language" => "de")
    end

    it "offers more on page 2 of 120 and not on page 3" do
      allow(open_answers).to receive(:list).and_return("items" => items, "total" => 120, "page" => 2)
      list_answers "question_id=12&page=2"
      expect(page.find("#mitmachbox-open-answers-12-more")).to have_link t_oa("more")

      allow(open_answers).to receive(:list).and_return("items" => items, "total" => 120, "page" => 3)
      list_answers "question_id=12&page=3"
      expect(page).to have_no_link t_oa("more")
    end

    it "treats a question id with trailing junk as its number" do
      list_answers "question_id=#{CGI.escape('12"><x')}"

      expect(response).to have_http_status(:ok)
      expect(open_answers).to have_received(:list).with(survey_id, hash_including(question_id: 12))
      expect(response.body).not_to include "<x"
      expect(page).to have_css("turbo-frame#mitmachbox-open-answers-12")
    end

    it "answers 404 without a usable question id" do
      get index_path
      expect(response).to have_http_status(:not_found)

      get "#{index_path}?question_id=0"
      expect(response).to have_http_status(:not_found)

      get "#{index_path}?question_id=abc"
      expect(response).to have_http_status(:not_found)

      expect(open_answers).not_to have_received(:list)
    end

    it "ignores a page that is not a positive number" do
      list_answers "question_id=12&page=-4"

      expect(open_answers).to have_received(:list).with(survey_id, question_id: 12, page: 1, include_hidden: true)
    end

    it "does not take a filter value the results tab would refuse" do
      list_answers "question_id=12&channel=evil&language=%3Cb%3E"

      expect(open_answers).to have_received(:list).with(survey_id, question_id: 12, page: 1, include_hidden: true)
    end

    it "renders the frame with the failure inside it, status 200, when the platform cannot be reached" do
      allow(open_answers).to receive(:list).and_raise(Mitmachbox::ConnectionError.new)

      list_answers

      expect(response).to have_http_status(:ok)
      expect(page.find("turbo-frame#mitmachbox-open-answers-12")).to have_text t_oa("load_failed")
      expect(flash).to be_empty
    end

    it "renders the same failure for any other platform error" do
      allow(open_answers).to receive(:list).and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))

      list_answers

      expect(response).to have_http_status(:ok)
      expect(page.find("turbo-frame#mitmachbox-open-answers-12")).to have_text t_oa("load_failed")
    end

    it "never caches the list" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)

      list_answers
      list_answers

      expect(open_answers).to have_received(:list).twice
      expect(store.instance_variable_get(:@data).values.map(&:value).join).not_to include "Mehr Bänke bitte"
    end
  end

  describe "index as turbo stream (Mehr laden)" do
    let(:page_two) { { "id" => 601, "text" => "Zweite Seite", "source" => "web", "submitted_at" => "2026-11-25T08:00:00Z", "hidden" => false, "location" => nil } }

    it "appends the next page to the list and replaces the more link" do
      allow(open_answers).to receive(:list).and_return("items" => [page_two], "total" => 120, "page" => 2)

      list_answers "question_id=12&page=2", headers: stream_headers

      expect(response.media_type).to eq "text/vnd.turbo-stream.html"
      expect(stream_targets("append")).to eq ["mitmachbox-open-answers-12-list"]
      expect(stream_targets("replace")).to eq ["mitmachbox-open-answers-12-more"]
      expect(stream_html("append", "mitmachbox-open-answers-12-list")).to have_css("#mitmachbox-open-answer-601", text: "Zweite Seite")
      expect(stream_html("replace", "mitmachbox-open-answers-12-more")).to have_link t_oa("more")
    end

    it "replaces the more link with an empty one on the last page" do
      allow(open_answers).to receive(:list).and_return("items" => [page_two], "total" => 51, "page" => 2)

      list_answers "question_id=12&page=2", headers: stream_headers

      more = stream_html("replace", "mitmachbox-open-answers-12-more")
      expect(more).to have_css("#mitmachbox-open-answers-12-more")
      expect(more).to have_no_link t_oa("more")
    end

    it "shows the failure in the frame's notice and leaves the list alone" do
      allow(open_answers).to receive(:list).and_raise(Mitmachbox::ConnectionError.new)

      list_answers "question_id=12&page=2", headers: stream_headers

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/vnd.turbo-stream.html"
      expect(stream_targets("append")).to be_empty
      expect(stream_html("update", "mitmachbox-open-answers-12-notice")).to have_text t_oa("load_failed")
      expect(flash).to be_empty
    end
  end

  describe "markup in a text (Review Focus 1)" do
    let(:markup) { "<script>alert(1)</script><b>x</b>" }
    let(:markup_item) { visible_item.merge("text" => markup) }

    it "shows it as typed in the index" do
      allow(open_answers).to receive(:list).and_return("items" => [markup_item], "total" => 1, "page" => 1)

      list_answers

      expect(response.body).not_to include "<script>alert(1)</script>"
      expect(response.body).not_to include "<b>x</b>"
      expect(response.body).to include "&lt;script&gt;alert(1)&lt;/script&gt;&lt;b&gt;x&lt;/b&gt;"
      expect(page.find("#mitmachbox-open-answer-501 [style*='pre-line']").text).to eq markup
    end

    it "shows it as typed in a page appended by Mehr laden" do
      allow(open_answers).to receive(:list).and_return("items" => [markup_item], "total" => 120, "page" => 2)

      list_answers "question_id=12&page=2", headers: stream_headers

      expect(response.body).not_to include "<script>alert(1)</script>"
      expect(response.body).not_to include "<b>x</b>"
      expect(response.body).to include "&lt;script&gt;alert(1)&lt;/script&gt;"
    end

    it "shows it as typed in the stream of an update" do
      allow(open_answers).to receive(:update).and_return(markup_item.merge("hidden" => true))

      patch "#{index_path}/501", params: { hidden: "true", question_id: 12 }, headers: stream_headers

      expect(response.body).not_to include "<script>alert(1)</script>"
      expect(response.body).not_to include "<b>x</b>"
      expect(response.body).to include "&lt;script&gt;alert(1)&lt;/script&gt;"
    end

    it "escapes a place name with markup" do
      allow(open_answers).to receive(:list).and_return("items" => [visible_item.merge("location" => "<i>Rathaus</i>")], "total" => 1, "page" => 1)

      list_answers

      expect(response.body).not_to include "<i>Rathaus</i>"
      expect(response.body).to include "&lt;i&gt;Rathaus&lt;/i&gt;"
    end

    it "carries no text in the request the platform gets or in any URL or DOM id of the frame" do
      allow(open_answers).to receive(:list).and_return("items" => [markup_item], "total" => 120, "page" => 1)

      list_answers

      links = page.all("a[href], form[action]").map { |node| node[:href] || node[:action] }
      ids = page.all("[id]").map { |node| node[:id] }
      expect((links + ids).join(" ")).not_to match(/script|alert/)
    end
  end

  describe "update" do
    it "sends hidden true and answers with a stream that replaces the item from the response" do
      patch "#{index_path}/501", params: { hidden: "true", question_id: 12 }, headers: stream_headers

      expect(open_answers).to have_received(:update).with(survey_id, 501, hidden: true)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/vnd.turbo-stream.html"
      expect(stream_targets("replace")).to eq ["mitmachbox-open-answer-501"]
      item = stream_html("replace", "mitmachbox-open-answer-501")
      expect(item).to have_css("#mitmachbox-open-answer-501", text: "Mehr Bänke bitte")
      expect(item).to have_text t_oa("hidden_flag")
      expect(item).to have_button t_oa("show")
      expect(stream_html("update", "mitmachbox-open-answers-12-notice")).to have_text t_oa("hidden_done")
      expect(open_answers).not_to have_received(:list)
    end

    it "sends hidden false to show a text again" do
      allow(open_answers).to receive(:update).and_return(hidden_item.merge("hidden" => false))

      patch "#{index_path}/502", params: { hidden: "false", question_id: 12 }, headers: stream_headers

      expect(open_answers).to have_received(:update).with(survey_id, 502, hidden: false)
      item = stream_html("replace", "mitmachbox-open-answer-502")
      expect(item).to have_no_text t_oa("hidden_flag")
      expect(item).to have_button t_oa("hide")
      expect(stream_html("update", "mitmachbox-open-answers-12-notice")).to have_text t_oa("shown_done")
    end

    it "refuses a hidden value that is neither true nor false, writing nothing" do
      patch "#{index_path}/501", params: { hidden: "maybe", question_id: 12 }, headers: stream_headers

      expect(response).to have_http_status(:bad_request)
      expect(open_answers).not_to have_received(:update)
    end

    it "redirects to the results tab with the fixed sentence as HTML" do
      patch "#{index_path}/501", params: { hidden: "true" }

      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq t_oa("hidden_done")
    end

    it "expires the cached figures, so the next results request asks the platform again" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)

      get tab_path
      get tab_path
      expect(results_resource).to have_received(:find).once

      patch "#{index_path}/501", params: { hidden: "true", question_id: 12 }, headers: stream_headers
      get tab_path

      expect(results_resource).to have_received(:find).twice
    end
  end

  describe "destroy" do
    it "deletes on the platform and answers with a stream that removes the item" do
      delete "#{index_path}/501", params: { question_id: 12 }, headers: stream_headers

      expect(open_answers).to have_received(:delete).with(survey_id, 501)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/vnd.turbo-stream.html"
      expect(stream_targets("remove")).to eq ["mitmachbox-open-answer-501"]
      expect(stream_html("update", "mitmachbox-open-answers-12-notice")).to have_text t_oa("deleted_done")
    end

    it "redirects to the results tab with the fixed sentence as HTML" do
      delete "#{index_path}/501"

      expect(response).to redirect_to(tab_path)
      expect(flash[:notice]).to eq t_oa("deleted_done")
    end

    it "expires the cached figures" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)

      get tab_path
      delete "#{index_path}/501", params: { question_id: 12 }, headers: stream_headers
      get tab_path

      expect(results_resource).to have_received(:find).twice
    end
  end

  describe "two admins on the same text (Review Focus 5)" do
    before do
      allow(open_answers).to receive(:update).and_raise(Mitmachbox::NotFoundError.new(http_status: 404, api_code: "not_found"))
      allow(open_answers).to receive(:delete).and_raise(Mitmachbox::NotFoundError.new(http_status: 404, api_code: "not_found"))
    end

    it "removes the row and says so in the frame when hiding a text that is gone" do
      patch "#{index_path}/501", params: { hidden: "true", question_id: 12 }, headers: stream_headers

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/vnd.turbo-stream.html"
      expect(stream_targets("remove")).to eq ["mitmachbox-open-answer-501"]
      expect(stream_html("update", "mitmachbox-open-answers-12-notice")).to have_text t_oa("gone")
      expect(flash).to be_empty
    end

    it "removes the row and says so in the frame when deleting a text that is gone" do
      delete "#{index_path}/501", params: { question_id: 12 }, headers: stream_headers

      expect(response).to have_http_status(:ok)
      expect(stream_targets("remove")).to eq ["mitmachbox-open-answer-501"]
      expect(stream_html("update", "mitmachbox-open-answers-12-notice")).to have_text t_oa("gone")
    end

    it "expires the cached figures, the text is gone for everyone" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)

      get tab_path
      delete "#{index_path}/501", params: { question_id: 12 }, headers: stream_headers
      get tab_path

      expect(results_resource).to have_received(:find).twice
    end

    it "redirects to the results tab with the sentence as HTML" do
      delete "#{index_path}/501"

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_oa("gone")
    end
  end

  describe "other platform errors on update and destroy" do
    let(:down) { Mitmachbox::ConnectionError.new }

    it "shows the failure in the frame's notice for a stream and leaves the row" do
      allow(open_answers).to receive(:update).and_raise(down)

      patch "#{index_path}/501", params: { hidden: "true", question_id: 12 }, headers: stream_headers

      expect(response).to have_http_status(:ok)
      expect(stream_targets("remove")).to be_empty
      expect(stream_targets("replace")).to be_empty
      notice = stream_html("update", "mitmachbox-open-answers-12-notice")
      expect(notice).to have_text t_oa("change_failed")
      expect(notice).to have_text t_err("connection")
      expect(flash).to be_empty
    end

    it "shows the failure of a delete in the frame's notice" do
      allow(open_answers).to receive(:delete).and_raise(down)

      delete "#{index_path}/501", params: { question_id: 12 }, headers: stream_headers

      notice = stream_html("update", "mitmachbox-open-answers-12-notice")
      expect(notice).to have_text t_oa("delete_failed")
      expect(notice).to have_text t_err("connection")
    end

    it "redirects to the results tab with the error text, never to Boxen & Zeitplan" do
      allow(open_answers).to receive(:update).and_raise(down)

      patch "#{index_path}/501", params: { hidden: "true" }

      expect(response).to redirect_to(tab_path)
      expect(response.location).not_to include "mitmachbox_deployments"
      expect(flash[:alert]).to include t_oa("change_failed")
      expect(flash[:alert]).to include t_err("connection")
    end

    it "redirects a failed delete as HTML with its own sentence" do
      allow(open_answers).to receive(:delete).and_raise(Mitmachbox::ApiError.new(http_status: 503))

      delete "#{index_path}/501"

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to include t_oa("delete_failed")
      expect(flash[:alert]).to include t_err("generic")
    end

    it "explains a survey of no project of this instance" do
      allow(open_answers).to receive(:delete).and_raise(Mitmachbox::ForbiddenError.new(http_status: 403, api_code: "foreign_project"))

      delete "#{index_path}/501"

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to include t_err("deployment_foreign_project")
    end

    it "does not expire the cached figures when nothing was written" do
      store = ActiveSupport::Cache::MemoryStore.new
      allow(Rails).to receive(:cache).and_return(store)
      allow(open_answers).to receive(:update).and_raise(down)

      get tab_path
      patch "#{index_path}/501", params: { hidden: "true", question_id: 12 }, headers: stream_headers
      get tab_path

      expect(results_resource).to have_received(:find).once
    end
  end

  describe "export" do
    it "sends the platform's bytes as a CSV file named after the phase and the day, hidden texts included" do
      get export_path

      expect(open_answers).to have_received(:export_csv).with(survey_id, include_hidden: true)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq "text/csv"
      expect(response.body.b).to eq "﻿Frage;Antwort\n".b
      expect(response.headers["Content-Disposition"])
        .to include "mitmachbox-eigene-antworten-#{projekt_phase.id}-#{Time.zone.today}.csv"
    end

    it "goes back to the results tab with the error text when the platform fails" do
      allow(open_answers).to receive(:export_csv).and_raise(Mitmachbox::ConnectionError.new)

      get export_path

      expect(response).to redirect_to(tab_path)
      expect(flash[:alert]).to eq t_err("connection")
    end
  end

  describe "no text in a flash" do
    it "leaves every flash free of the texts after hide, show, delete and failures" do
      patch "#{index_path}/501", params: { hidden: "true" }
      expect(flash.to_h.values.join).not_to include "Bänke"

      allow(open_answers).to receive(:update).and_return(hidden_item.merge("hidden" => false))
      patch "#{index_path}/502", params: { hidden: "false" }
      expect(flash.to_h.values.join).not_to include "laut"

      delete "#{index_path}/501"
      expect(flash.to_h.values.join).not_to include "Bänke"

      allow(open_answers).to receive(:delete).and_raise(Mitmachbox::ApiError.new(http_status: 500))
      delete "#{index_path}/501"
      expect(flash.to_h.values.join).not_to include "Bänke"
    end
  end

  describe "rights and prerequisites" do
    let(:manager) { create(:projekt_manager) }

    context "without the right to update the phase" do
      before do
        create(:projekt_manager_assignment, :moderate, projekt: projekt_phase.projekt, projekt_manager: manager)
        login_as(manager.user)
      end

      it "refuses a stream GET with 403 and an empty body" do
        list_answers headers: { "Accept" => "text/vnd.turbo-stream.html" }

        expect(response).to have_http_status(:forbidden)
        expect(response.body).to be_empty
        expect(flash).to be_empty
        expect(open_answers).not_to have_received(:list)
      end

      it "refuses the frame GET with a 403 stream that puts the sentence into the frame" do
        get "#{index_path}?question_id=12", headers: { "Turbo-Frame" => "mitmachbox-open-answers-12" }

        expect(response).to have_http_status(:forbidden)
        expect(response.body).to include "mitmachbox-open-answers-12"
        expect(open_answers).not_to have_received(:list)
      end

      it "refuses update, destroy and export, writing nothing" do
        patch "#{index_path}/501", params: { hidden: "true" }, headers: stream_headers
        expect(response).to have_http_status(:redirect)

        delete "#{index_path}/501"
        expect(response).to redirect_to(root_path)
        expect(flash[:alert]).to eq I18n.t("adm.not_authorized", locale: manager.user.locale.presence || I18n.default_locale)

        get export_path
        expect(response).to redirect_to(root_path)

        expect(open_answers).not_to have_received(:update)
        expect(open_answers).not_to have_received(:delete)
        expect(open_answers).not_to have_received(:export_csv)
      end
    end

    context "without a survey on the platform" do
      before { projekt_phase.update_column(:mitmachbox_survey_id, nil) }

      it "redirects every action to the overview tab" do
        overview = mitmachbox_overview_adm_projekts_phase_path(projekt_phase)

        list_answers
        expect(response).to redirect_to(overview)

        patch "#{index_path}/501", params: { hidden: "true" }
        expect(response).to redirect_to(overview)

        delete "#{index_path}/501"
        expect(response).to redirect_to(overview)

        get export_path
        expect(response).to redirect_to(overview)

        expect(open_answers).not_to have_received(:list)
        expect(open_answers).not_to have_received(:update)
        expect(open_answers).not_to have_received(:delete)
        expect(open_answers).not_to have_received(:export_csv)
      end
    end
  end
end
