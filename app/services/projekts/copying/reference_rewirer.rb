class Projekts::Copying::ReferenceRewirer < ApplicationService
  MAP_EMBED_SELECTOR = ".js-projekt-map-embed[data-map-phase-id]".freeze

  # The model each poll-question reference points at, so a source id is only
  # ever looked up against the right half of the IdMap.
  QUESTION_REFERENCE_MODELS = {
    "parent_question_id" => Poll::Question,
    "next_question_id" => Poll::Question,
    "contextualize_by_poll_question_id" => Poll::Question,
    "contexted_clone_of_poll_question_id" => Poll::Question,
    "context_id" => Poll::Question::Answer
  }.freeze

  # `source_hosts` are the hosts the source projekt answers on: a phase link
  # written with its full address is only one of ours on those.
  def initialize(bundle:, copy:, id_map:, source_hosts: [])
    @bundle = bundle
    @copy = copy
    @id_map = id_map
    @source_hosts = source_hosts
  end

  # Every reference below named a record of the source and was left null while
  # the graph was rebuilt. They can only be resolved once the whole graph
  # exists, so they are written in one pass at the end.
  def call
    rewire_poll_questions
    rewire_poll_answers
    rewire_polls
    rewire_livestream_questions
    rewire_navbar_items
    rewire_content_blocks
    rewire_page_content
    rewire_phase_links
  end

  private

    attr_reader :bundle, :copy, :id_map, :source_hosts

    def poll_nodes
      @poll_nodes ||= Array(bundle["phases"])
        .flat_map { |node| Array(node.dig("resources", "polls")) }
    end

    def question_nodes
      @question_nodes ||= poll_nodes.flat_map { |node| Array(node["questions"]) }
    end

    # Poll::Question rejects a parent from another poll, so these five columns
    # were left null when the copy was inserted and are written here instead.
    # update_all skips validation on purpose: the resulting graph is valid, only
    # the intermediate state was not.
    def rewire_poll_questions
      question_nodes.each do |node|
        references = QUESTION_REFERENCE_MODELS.each_with_object({}) do |(name, model), result|
          result[name] = mapped(model, node.dig("references", name))
        end
        next if references.values.all?(&:blank?)

        copy_question_id = mapped(Poll::Question, node["source_id"])
        next if copy_question_id.blank?

        Poll::Question.where(id: copy_question_id).update_all(references)
      end
    end

    def rewire_poll_answers
      question_nodes.flat_map { |node| Array(node["answers"]) }.each do |node|
        next_question_id = mapped(Poll::Question, node.dig("references", "next_question_id"))
        next if next_question_id.blank?

        copy_answer_id = mapped(Poll::Question::Answer, node["source_id"])
        next if copy_answer_id.blank?

        Poll::Question::Answer.where(id: copy_answer_id)
          .update_all(next_question_id: next_question_id)
      end
    end

    # budget_id is excluded when the poll is copied (it is unique per poll), so
    # the copy has nothing to read back -- the link comes off the bundle.
    def rewire_polls
      poll_nodes.each do |node|
        copy_budget_id = mapped(Budget, node.dig("references", "budget_id"))
        next if copy_budget_id.blank?

        copy_poll_id = mapped(Poll, node["source_id"])
        next if copy_poll_id.blank?

        Poll.where(id: copy_poll_id).update_all(budget_id: copy_budget_id)
      end
    end

    def rewire_livestream_questions
      nodes = Array(bundle["phases"]).flat_map { |node| Array(node.dig("resources", "questions")) }

      nodes.each do |node|
        copy_livestream_id = mapped(ProjektLivestream, node.dig("references", "projekt_livestream_id"))
        next if copy_livestream_id.blank?

        copy_question_id = mapped(ProjektQuestion, node["source_id"])
        next if copy_question_id.blank?

        ProjektQuestion.where(id: copy_question_id).update_all(projekt_livestream_id: copy_livestream_id)
      end
    end

    # A link into this copy is mapped. A link to anything else -- a global page,
    # another projekt's item -- can only keep the id it had, which is an answer
    # within this instance and nowhere else, so the fallback comes out of
    # local_references and an imported item simply arrives unlinked.
    def rewire_navbar_items
      Array(bundle["navbar_items"]).each do |node|
        copy_navbar_item_id = mapped(NavbarItem, node["source_id"])
        next if copy_navbar_item_id.blank?

        NavbarItem.where(id: copy_navbar_item_id).update_all(
          parent_id: mapped_or_local(NavbarItem, node, "parent_id"),
          landing_page_id: mapped_or_local(SiteCustomization::Page, node, "landing_page_id"),
          linked_page_id: mapped_or_local(SiteCustomization::Page, node, "linked_page_id")
        )
      end
    end

    def rewire_content_blocks
      SiteCustomization::ContentBlock.where(projekt_id: copy.id).find_each do |content_block|
        content_block.translations.each do |translation|
          rewritten = rewrite_html(translation.body)
          next if rewritten == translation.body

          translation.update_column(:body, rewritten)
        end
      end
    end

    def rewire_page_content
      page = copy.page
      return if page.blank?

      page.translations.each do |translation|
        rewritten = rewrite_html(translation.content)
        next if rewritten == translation.content

        translation.update_column(:content, rewritten)
      end
    end

    # Two things inside stored HTML point at the source: the phase id a map
    # embed renders (HasEmbeddableShortcodes reads data-map-phase-id) and the
    # storage key of every image URL. An imported bundle duplicates no blob, so
    # its key map is empty and only the embeds are rewritten.
    def rewrite_html(html)
      return html if html.blank?

      rewrite_blob_keys(rewrite_map_embeds(html))
    end

    def rewrite_map_embeds(html)
      return html if html.exclude?("js-projekt-map-embed")

      fragment = Nokogiri::HTML::DocumentFragment.parse(html)
      rewritten = false

      fragment.css(MAP_EMBED_SELECTOR).each do |embed|
        copy_phase_id = mapped(ProjektPhase, embed["data-map-phase-id"].to_i)
        next if copy_phase_id.blank?

        embed["data-map-phase-id"] = copy_phase_id.to_s
        rewritten = true
      end

      return html if !rewritten

      fragment.to_html
    end

    def rewrite_blob_keys(html)
      id_map.blob_keys.reduce(html) do |result, (source_key, copy_key)|
        result.gsub(source_key, copy_key)
      end
    end

    # An editor can link to a phase from any text of a projekt, not only from a
    # content block: a phase description, a milestone, the link of an event. So
    # every text column of every copied record is looked at, in one query per
    # table that only returns the rows holding a phase link.
    def rewire_phase_links
      id_map.copy_ids_by_model.each do |model_name, ids|
        model = model_name.constantize
        translated_names = translated_names_of(model)

        rewrite_link_columns(model.unscoped.where(id: ids), except: translated_names)
        next if translated_names.empty?

        translations = model.translation_class
        foreign_key = model.reflect_on_association(:translations).foreign_key
        rewrite_link_columns(translations.unscoped.where(foreign_key => ids))
      end
    end

    def rewrite_link_columns(records, except: [])
      model = records.klass
      text_columns = model.columns.select { |column| column.type.in?(%i[string text]) && !column.array? }
      names = text_columns.map(&:name) - except
      return if names.empty?

      holds_a_link = names
        .map { |name| model.arel_table[name].matches("%#{Projekts::Copying::PhaseLinkRewriter::PARAMETER}%") }
        .reduce(:or)

      records.where(holds_a_link).find_each do |record|
        changes = names.index_with { |name| phase_link_rewriter.call(record.read_attribute(name)) }
          .reject { |name, text| text == record.read_attribute(name) }

        record.update_columns(changes) if changes.any?
      end
    end

    def translated_names_of(model)
      return [] if !model.respond_to?(:translated_attribute_names)

      model.translated_attribute_names.map(&:to_s)
    end

    def phase_link_rewriter
      @phase_link_rewriter ||= Projekts::Copying::PhaseLinkRewriter.new(
        id_map: id_map,
        source_slug: bundle.dig("source", "page_slug"),
        source_hosts: source_hosts,
        copy_slug: copy.page&.slug,
        copy_base_url: Setting["url"]
      )
    end

    def mapped(model_class, source_id)
      id_map.copy_id_for(model_class, source_id)
    end

    def mapped_or_local(model_class, node, name)
      mapped(model_class, node.dig("references", name)) || node.dig("local_references", name)
    end
end
