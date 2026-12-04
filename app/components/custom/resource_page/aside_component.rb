# frozen_string_literal: true

# The side column of a detail page, the same for proposals, budget investments, ideas and
# deficiency reports. First one card with who brought the entry in, where its support stands
# and the way to share it; on a phone the support leaves that card for a slim bar at the lower
# edge. Then what everybody may open (community, video, related content, documents), then
# what the author may do with the entry, then following and reporting, and last what the
# administration may do.
#
# A page hands in what its module offers; the order, the look and the conditions every module
# shares (signed in, not a guest) live here.
class ResourcePage::AsideComponent < ApplicationComponent
  # A card of the module itself, above everything else (where a poll stands, for example).
  renders_one :lead
  # The support area of the module: a button, a rating, a ballot or only a count.
  renders_one :support
  # What the module adds to the first card, between the support and the sharing. Unlike the
  # support it stays in the card on a phone.
  renders_one :module_area
  # What the author may do with the entry: one row each, a sign in front. What takes the
  # entry away (danger) stands last in the page that hands it in. The word stays short;
  # who does not see the heading of the card hears it after the word.
  renders_many :own_links, ->(url:, text:, icon:, danger: false, **options) do
    link_to(url, class: ["dt-detail-row", ("-danger" if danger)], **options) do
      safe_join([
        tag.i(class: icon, aria: { hidden: true }),
        tag.span(class: "dt-detail-row--text") do
          safe_join([text, tag.span(": #{t("custom.shared.detail.own_entry")}", class: "dt-sr")])
        end,
        (tag.i(class: "fas fa-chevron-right dt-detail-row--go", aria: { hidden: true }) unless danger)
      ].compact)
    end
  end
  # What the administration may do with the entry.
  renders_one :admin

  attr_reader :resource, :date, :support_title, :share

  delegate :current_user, :can?, :show_flag_action?, :show_unflag_action?,
           :show_related_contents_block?, :find_or_build_follow, :sanitize_and_auto_link, to: :helpers

  # date:          when the entry came in, for the author line
  # support_title: the name of the support area, for who does not see the button
  # share:         the locals of shared/social_share, nil where the module does not offer it
  # community:     the community of the entry is open to the visitor
  # video_link:    the phase offers the video as a link here instead of in the sheet
  # documents:     the module shows attached documents
  # follow:        the phase offers to follow the entry
  # report:        the phase offers to report the entry
  # author:        false where the page names nobody, although the entry has an author
  def initialize(resource:, date: nil, support_title: nil, share: nil, community: false,
                 video_link: false, documents: false, follow: false, report: false, author: true)
    @resource = resource
    @date = date
    @support_title = support_title
    @share = share
    @community = community
    @video_link = video_link
    @documents = documents
    @follow = follow
    @report = report
    @author = author
  end

  def show_author?
    @author && !resource.try(:submitted_anonymously?) && resource.try(:author).present?
  end

  def share?
    share.present?
  end

  def action_card?
    show_author? || support? || module_area? || share?
  end

  def community?
    @community && resource.try(:community).present?
  end

  def video_link?
    @video_link && resource.try(:video_url).present?
  end

  def related_content?
    resource.respond_to?(:related_contents) && resource.respond_to?(:projekt_phase) &&
      show_related_contents_block?(resource)
  end

  def documents?
    @documents && resource.try(:documents).present?
  end

  def signed_in_citizen?
    current_user.present? && !current_user.guest?
  end

  def follow?
    @follow && signed_in_citizen?
  end

  def report?
    @report && !current_user&.guest? &&
      (show_flag_action?(resource) || show_unflag_action?(resource))
  end
end
