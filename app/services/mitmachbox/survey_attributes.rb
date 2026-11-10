# Single source for the survey attributes Consul derives from a Mitmachbox phase:
# title, project payload and run dates. Used by survey creation and by sync.
class Mitmachbox::SurveyAttributes
  TITLE_MAX_LENGTH = 120

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
  end

  def title
    suffix = " (##{@projekt_phase.id})"

    [projekt_title, @projekt_phase.title].map(&:presence).compact
      .join(" – ")
      .truncate(TITLE_MAX_LENGTH - suffix.length) + suffix
  end

  def project
    {
      external_id: projekt.id.to_s,
      title: projekt_title.presence,
      description: description.presence,
      url: absolute_url
    }.compact
  end

  def schedule
    {
      starts_on: @projekt_phase.start_date&.iso8601,
      ends_on: @projekt_phase.end_date&.iso8601
    }
  end

  # include_schedule: false leaves the run dates out (title and project only).
  def to_h(include_schedule: true)
    attributes = { title: title, project: project }
    include_schedule ? attributes.merge(schedule) : attributes
  end

  # The subtitle as plain text: line breaks and paragraph ends become a space
  # so words do not run together, then tags out and whitespace squished.
  def description
    html = page&.subtitle.to_s.gsub(%r{<br\s*/?>|</p>}i, " ")

    ActionController::Base.helpers.strip_tags(html).squish
  end

  # The platform rejects project urls that are not absolute http(s) with 422,
  # so a missing or relative instance url must leave the key out.
  def absolute_url
    return if page.nil? || Setting["url"].blank?

    url = page.full_url
    uri = URI.parse(url)

    url if uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    nil
  end

  private

    def projekt
      @projekt_phase.projekt
    end

    def page
      projekt.page
    end

    def projekt_title
      page&.title.presence || projekt.title
    end
end
