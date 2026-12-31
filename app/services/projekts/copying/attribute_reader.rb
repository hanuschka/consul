# Turns one serialized node back into an unsaved record. Both a local copy and
# a cross-instance import read nodes of the same shape, so this is the only
# place that knows how to make a record out of one.
class Projekts::Copying::AttributeReader
  class UnexpectedModelError < StandardError; end

  # Every model a projekt bundle can contain, as base classes -- phases and
  # their resources are STI, so subclasses are accepted too. A node naming
  # anything else is refused rather than constantized: an imported bundle
  # arrives from another instance and is not trusted input.
  PERMITTED_BASE_MODELS = [
    Projekt,
    ProjektPhase,
    ProjektSetting,
    ProjektPhaseSetting,
    SiteCustomization::Page,
    SiteCustomization::ContentBlock,
    SiteCustomization::EmailTemplate,
    MapLocation,
    MapLayer,
    Milestone,
    ProgressBar,
    NavbarItem,
    UserResourceCriteria,
    ProjektPointOfInterestCategory,
    Image,
    Document,
    AdminImage,
    Poll,
    Poll::Question,
    Poll::Question::Answer,
    Poll::Question::Answer::Video,
    Poll::Question::Row,
    VotationType,
    Budget,
    Budget::Group,
    Budget::Heading,
    Budget::Phase,
    Budget::AssignmentField,
    Budget::AssignmentValue,
    Formular,
    FormularField,
    FormularFollowUpLetter,
    ProjektQuestion,
    ProjektQuestionOption,
    Legislation::Process,
    Legislation::DraftVersion,
    *Projekts::Copying::PhaseResourceCopier::PLAIN_RESOURCE_MODELS
  ].freeze

  CLASS_NAME = /\A[A-Z][A-Za-z0-9]*(?:::[A-Z][A-Za-z0-9]*)*\z/

  # An export strips every foreign key, so a record that requires an author
  # arrives without one. The admin the copy belongs to is the closest thing the
  # target has. A local copy carries the source's author and is left alone.
  def initialize(author:)
    @author = author
  end

  def source_id(node)
    node["source_id"]
  end

  def model(node)
    name = node["model"].to_s
    raise UnexpectedModelError, "malformed model name" if !name.match?(CLASS_NAME)

    model = name.safe_constantize

    if !model.is_a?(Class) || PERMITTED_BASE_MODELS.none? { |base| model <= base }
      raise UnexpectedModelError, "#{name} may not be copied"
    end

    model
  end

  def attributes(node, except: [])
    model = model(node)
    attributes = known_columns_only(node, model).except(*except.map(&:to_s))
    return attributes if !model.column_names.include?("author_id")
    return attributes if attributes["author_id"].present?

    attributes.merge("author_id" => author&.id)
  end

  def translations(node, except: [])
    excluded = except.map(&:to_s)

    (node["translations"] || {}).transform_values { |values| values.except(*excluded) }
  end

  private

    attr_reader :author

    # Two instances are rarely on the same deploy, so a bundle can name a column
    # this one has not migrated yet. Dropping it costs that one value; letting
    # ActiveRecord raise costs the whole import at its first record.
    def known_columns_only(node, model)
      attributes = node["attributes"] || {}
      unknown = attributes.keys - model.column_names - translated_names(model)
      return attributes if unknown.empty?

      Rails.logger.warn(
        "[Projekts::Copying::AttributeReader] #{model.name} has no column " \
        "#{unknown.join(", ")} -- dropped from the copy"
      )

      attributes.except(*unknown)
    end

    # A serialized node keeps translated attributes in `translations`, but a
    # hand-built one may not, and Globalize defines a setter for each -- so they
    # are known even though they are not columns.
    def translated_names(model)
      return [] if !model.respond_to?(:translated_attribute_names)

      model.translated_attribute_names.map(&:to_s)
    end
end
