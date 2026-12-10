# Which picture of the project's board (Tafel) the citizen page hangs behind
# the drawn box, and the state it belongs to. The platform holds one board per
# project: designed there, uploaded as a finished file, or, for a foil
# project, the organisation's Dauertafel with the project's foil on its
# exchange field.
#
# Called by the picture's own request (MitmachboxScenesController), never by
# the projekt page: the page does not wait for the platform.
class Mitmachbox::PublicTafelService
  # Short, because a change of the board on the platform does not expire it.
  CACHE_TTL = 1.minute
  # A failed lookup is remembered this long, so a hanging platform is asked
  # once a minute instead of by every visitor.
  FAILURE_TTL = 1.minute
  # A survey stays in its project.
  PROJECT_ID_TTL = 1.hour
  OPEN_TIMEOUT = 2
  READ_TIMEOUT = 5

  # The platform's board in millimetres (its TafelGeometry), for a project
  # payload that carries none: the trim, the print bleed around it and the
  # exchange field a foil lies on.
  GEOMETRY = {
    "trim" => { "w" => 420.0, "h" => 594.0 },
    "bleed" => 3.0,
    "field" => { "x" => 20.0, "y" => 65.0, "w" => 380.0, "h" => 280.0 }
  }.freeze

  def self.call(projekt_phase)
    new(projekt_phase).call
  end

  def self.cache_key(survey_id)
    "mitmachbox/public_tafel/#{survey_id}"
  end

  def self.failure_key(survey_id)
    "mitmachbox/public_tafel_failed/#{survey_id}"
  end

  def initialize(projekt_phase)
    @projekt_phase = projekt_phase
  end

  # Nil where there is no picture to show: no survey, no board yet, the
  # platform away. The page then keeps its plain board.
  def call
    return if survey_id.blank? || !Mitmachbox.configured?
    return if Rails.cache.read(self.class.failure_key(survey_id))

    Rails.cache.fetch(self.class.cache_key(survey_id), expires_in: CACHE_TTL) { fetch }
  rescue Mitmachbox::Error => e
    Rails.logger.warn("[Mitmachbox] public board unavailable for phase #{@projekt_phase.id}: #{e.message}")
    Rails.cache.write(self.class.failure_key(survey_id), true, expires_in: FAILURE_TTL)
    nil
  end

  private

    def survey_id
      @projekt_phase.mitmachbox_survey_id
    end

    def fetch
      id = project_id
      return if id.blank?

      project = client.projects.find(id)
      plate = client.dauertafel.find if project["tafel_source"].to_s == "foil"
      layers = layers_of(project, plate)
      return if layers.empty?

      {
        "project_id" => project["id"],
        "version" => version_of(project, plate),
        # Bottom first. "bleed": the picture comes with the print bleed around it.
        "layers" => layers,
        "geometry" => geometry_of(project)
      }
    end

    def project_id
      key = "mitmachbox/public_tafel_project/#{survey_id}"

      Rails.cache.fetch(key, expires_in: PROJECT_ID_TTL, skip_nil: true) do
        client.surveys.find(survey_id).dig("project", "id")
      end
    end

    # A generated board, foil or plate is the print page with its bleed; an
    # uploaded file is shown as it is (as the admin preview does).
    def layers_of(project, plate)
      case project["tafel_source"].to_s
      when "foil"
        return [] if plate.blank?

        [layer("plate", bleed: plate["source"].to_s != "upload"),
         layer("foil", bleed: project["foil_source"].to_s != "upload")]
      when "upload"
        project["tafel_upload"].present? ? [layer("tafel", bleed: false)] : []
      else
        project["design"].present? ? [layer("tafel", bleed: true)] : []
      end
    end

    def layer(name, bleed:)
      { "name" => name, "bleed" => bleed }
    end

    # Changes with every save of the board, of its source and, for a foil
    # project, of the Dauertafel.
    def version_of(project, plate)
      parts = [project["updated_at"], project["tafel_source"], project["foil_source"],
               plate.to_h["updated_at"]]

      Digest::SHA256.hexdigest(parts.join("|")).first(16)
    end

    def geometry_of(project)
      sent = project["geometry"].to_h

      GEOMETRY.to_h do |key, default|
        value = sent[key]
        value = default if value.blank? || (default.is_a?(Hash) && !value.is_a?(Hash))

        [key, value.is_a?(Hash) ? default.merge(value.transform_values(&:to_f)) : value.to_f]
      end
    end

    def client
      @client ||= Mitmachbox::Client.new(open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT)
    end
end
