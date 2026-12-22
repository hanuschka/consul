# UN goals and targets are seeded from the same fixed list on every instance, so
# their code identifies one both here and on another instance, where their id
# would not. Own goals differ from instance to instance: their short code and
# title together have to match, or a "S1" would turn into somebody else's "S1".
class Projekts::Copying::Serializing::SDGCodeSerializer < ApplicationService
  MODEL_BY_TYPE = {
    "SDG::Goal" => SDG::Goal,
    "SDG::Target" => SDG::Target
  }.freeze

  def self.resolve(nodes)
    Array(nodes).filter_map do |node|
      model = MODEL_BY_TYPE[node["type"]]
      next if model.blank?
      next resolve_own_goal(node) if node["own"]

      model.find_by(code: node["code"])
    end
  end

  def self.resolve_own_goal(node)
    goal = SDG::Goal.own.find_by(short_code: node["code"])

    goal if goal.present? && own_title(goal) == node["title"]
  end
  private_class_method :resolve_own_goal

  def self.own_title(goal)
    Globalize.with_locale(I18n.default_locale) { goal.own_title }
  end

  def initialize(source:)
    @source = source
  end

  def call
    source.sdg_relations.filter_map do |relation|
      next if MODEL_BY_TYPE.exclude?(relation.related_sdg_type)

      related_sdg = relation.related_sdg
      next if related_sdg.blank?
      next serialize_own_goal(related_sdg) if related_sdg.is_a?(SDG::Goal) && related_sdg.own?

      { "type" => relation.related_sdg_type, "code" => related_sdg.code.to_s }
    end
  end

  private

    attr_reader :source

    def serialize_own_goal(goal)
      {
        "type" => "SDG::Goal",
        "own" => true,
        "code" => goal.short_code,
        "title" => self.class.own_title(goal)
      }
    end
end
