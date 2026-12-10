# frozen_string_literal: true

module Schemas
  module Projekts
    # Projekt schema definition for OpenAPI/Swagger documentation
    PROJEKT_SCHEMA = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'Unique identifier for the projekt', example: 1 },
        name: { type: :string, description: 'The name or title of the projekt', example: 'Sample Projekt' },
        title: { type: :string, nullable: true, description: 'The projekt page title (same value as page.title), exposed at the top level for convenience.', example: 'Sample Projekt Page' },
        subtitle: { type: :string, nullable: true, description: 'The projekt page subtitle (same value as page.subtitle).', example: 'A short tagline for the projekt' },
        image: { '$ref' => '#/components/schemas/Image' },
        text: { type: :string, description: 'The full projekt page content: the body of all content blocks (ordered by position) combined into a single string. Same value as text_html (already sanitized at save time, not re-processed here). Only present when include_text=true on the list endpoint; always present in the single projekt response. Empty string when the projekt has no content blocks.', example: '<h2>Welcome</h2><p>About this projekt.</p>' },
        text_html: { type: :string, description: 'The full projekt page content as HTML: the body of all content blocks (ordered by position) combined into a single string. Only present when include_text=true on the list endpoint; always present in the single projekt response. Empty string when the projekt has no content blocks.', example: '<h2>Welcome</h2><p>About this projekt.</p>' },
        parent_id: { type: :integer, nullable: true, description: 'ID of the parent projekt if this is a sub-projekt. Null if this is a top-level projekt.', example: nil },
        created_at: { type: :string, format: :datetime, description: 'Timestamp when the projekt was created', example: '2024-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :datetime, description: 'Timestamp when the projekt was last modified', example: '2024-01-01T00:00:00Z' },
        order_number: { type: :integer, nullable: true, description: 'The display order of this projekt among its siblings. Lower numbers appear first.', example: 1 },
        total_duration_start: { type: :string, format: :datetime, nullable: true, description: 'The project start date. When set, this defines when the projekt begins.', example: '2024-01-01T00:00:00Z' },
        total_duration_end: { type: :string, format: :datetime, nullable: true, description: 'The project end date. When set, this defines when the projekt concludes.', example: '2024-12-31T23:59:59Z' },
        comments_count: { type: :integer, nullable: true, description: 'The total number of comments on the projekt', example: 0 },
        geozone_affiliated: { type: :string, nullable: true, enum: ['no_affiliation', 'entire_city', 'only_geozones', nil], description: 'Which area the projekt belongs to: none, the entire city, or the geozones in geozone_affiliation_ids', example: 'only_geozones' },
        geozone_affiliation_ids: { type: :array, items: { type: :integer }, description: 'Geozones the projekt belongs to (used when geozone_affiliated is only_geozones)', example: [3, 4] },
        registered_address_district_affiliation_ids: { type: :array, items: { type: :integer }, description: 'Registered-address districts the projekt belongs to', example: [] },
        level: { type: :integer, nullable: true, description: 'The hierarchy level of the projekt. Level 1 is a top-level projekt, higher numbers indicate deeper nesting.', example: 1 },
        show_start_date_in_frontend: { type: [:boolean, :string], nullable: true, description: 'Whether to display the project start date on the frontend', example: true },
        show_end_date_in_frontend: { type: [:boolean, :string], nullable: true, description: 'Whether to display the project end date on the frontend', example: true },
        top_level_projekt_id: { type: :integer, nullable: true, description: 'ID of the top-level projekt in the hierarchy. Null if this is the top level.', example: nil },
        preview_code: { type: :string, nullable: true, description: 'A unique code used for generating preview links to the projekt before publication. Only returned to admin clients.', example: 'abc123' },
        color: { type: :string, nullable: true, description: 'Colour of the projekt as a hex code', example: '#004a83' },
        icon: { type: :string, nullable: true, description: 'Font Awesome icon name of the projekt', example: 'tree' },
        landing_page_id: { type: :integer, nullable: true, description: 'ID of the landing page the projekt links to', example: nil },
        activated: { type: :boolean, nullable: true, description: 'Whether the projekt is activated. Change it with the projekt setting projekt_feature.main.activate. Read-only here.', example: true },
        published_at: { type: :string, format: :date_time, nullable: true, description: 'When the projekt became publicly visible. Derived from activation; read-only.', example: '2024-01-01T00:00:00Z' },
        content_updated_at: { type: :string, format: :date_time, nullable: true, description: 'When the projekt content last changed (texts, settings, content blocks). Read-only.', example: '2024-02-01T10:00:00Z' },
        description: { type: :string, nullable: true, description: 'Short description of the projekt in the current language', example: 'Neighbourhood redesign' },
        translations: Schemas::Miscellaneous.translations_schema(%w[description]),
        tags: { type: :array, items: { type: :string }, description: 'Tags of the projekt', example: %w[environment mobility] },
        map_location: { '$ref' => '#/components/schemas/MapLocation' },
        page: {
          type: :object,
          nullable: true,
          description: 'The associated Projekt page containing content and metadata',
          properties: {
            title: { type: :string, nullable: true, description: 'The page title displayed in the frontend', example: 'Sample Projekt Page' },
            slug: { type: :string, nullable: true, description: 'URL-friendly identifier for the page', example: 'sample-projekt' },
            status: { type: :string, nullable: true, description: 'Publication status of the page. Projekt pages are always published; visibility follows the projekt. Read-only.', example: 'published' },
            published_at: { type: :string, format: :date_time, nullable: true, description: 'When the page was published. Read-only.', example: '2024-01-01T00:00:00Z' },
            translations: Schemas::Miscellaneous.translations_schema(%w[title subtitle]),
            image: { '$ref' => '#/components/schemas/Image' }
          },
          additionalProperties: false
        },
        projekt_settings: {
          type: :array,
          description: 'Configuration settings for the projekt as key-value pairs. Only present when include_projekt_settings=true on the list endpoint; always present in the single projekt response.',
          items: {
            type: :object,
            properties: {
              id: { type: :integer, description: 'ID of the setting row', example: 12 },
              key: { type: :string, description: 'Setting identifier (e.g., show_map, enable_comments)', example: 'show_map' },
              value: { type: :string, nullable: true, description: 'Setting value (e.g., true, false, or other values)', example: 'true' }
            }
          },
          example: [
            { key: 'show_map', value: 'true' },
            { key: 'enable_comments', value: 'false' }
          ]
        },
        projekt_phases: {
          type: :array,
          description: 'Array of phases this projekt contains (e.g., Comment phase, Voting phase)',
          items: { '$ref' => '#/components/schemas/ProjektPhase' }
        },
        content_blocks: {
          type: :array,
          description: 'Array of content blocks that compose the projekt page content, ordered by position. On GET (include_content_blocks=true) only blocks currently shown to visitors are listed. Create/update responses include it whenever the request carried content_blocks, and then list every block of the projekt, hidden and scheduled ones included.',
          items: { '$ref' => '#/components/schemas/ContentBlock' }
        }
      },
      required: %w[id name created_at updated_at translations tags map_location],
      additionalProperties: false
    }.freeze

    # Image response schema (matches ImageSerializer with include_variants: true)
    IMAGE_SCHEMA = {
      type: :object,
      nullable: true,
      description: 'An attached image (e.g. the projekt banner/cover) with its responsive variants.',
      properties: {
        id: { type: :integer, description: 'Unique identifier for the image', example: 1 },
        title: { type: :string, nullable: true, description: 'Image title or alt text', example: 'Cover Image' },
        credits: { type: :string, nullable: true, description: 'Image attribution or credits', example: 'Photo by John Doe' },
        ai_generated: { type: :boolean, description: 'True when the image was created or edited with AI. Drives the visible AI disclosure label on public pages.', example: false },
        url: { type: :string, description: 'URL to the original full-size image', example: 'https://example.com/images/page-image.jpg' },
        variants: {
          type: :object,
          description: 'URLs of resized variants keyed by maximum width in pixels, plus the original.',
          properties: {
            "150": { type: :string, nullable: true, description: 'Variant limited to 150px width', example: 'https://example.com/images/page-image-150.jpg' },
            "300": { type: :string, nullable: true, description: 'Variant limited to 300px width', example: 'https://example.com/images/page-image-300.jpg' },
            "450": { type: :string, nullable: true, description: 'Variant limited to 450px width', example: 'https://example.com/images/page-image-450.jpg' },
            "600": { type: :string, nullable: true, description: 'Variant limited to 600px width', example: 'https://example.com/images/page-image-600.jpg' },
            "900": { type: :string, nullable: true, description: 'Variant limited to 900px width', example: 'https://example.com/images/page-image-900.jpg' },
            "1200": { type: :string, nullable: true, description: 'Variant limited to 1200px width', example: 'https://example.com/images/page-image-1200.jpg' },
            "1920": { type: :string, nullable: true, description: 'Variant limited to 1920px width', example: 'https://example.com/images/page-image-1920.jpg' },
            original: { type: :string, description: 'URL to the original full-size image', example: 'https://example.com/images/page-image.jpg' }
          }
        }
      }
    }.freeze

    # Shared image attributes schema for API (matches image_attributes_api)
    IMAGE_ATTRIBUTES_API_SCHEMA = {
      type: :object,
      description: 'Attributes for updating the projekt page image. Provide attachment (base64-encoded)/title/credits to create/update, or _destroy=true to remove the image. Defaults: _destroy=false.',
      properties: {
        title: {
          type: :string,
          nullable: true,
          description: 'Human-readable title/alt text for the image. Optional.',
          example: 'Cover Image Title'
        },
        attachment: {
          type: :string,
          nullable: true,
          description: 'Base64-encoded image file data. Supported formats: JPEG, PNG, GIF, WebP. Example: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="'
        },
        credits: {
          type: :string,
          nullable: true,
          description: 'Attribution/credits for the image. Optional.',
          example: 'Photo by John Doe'
        },
        ai_generated: {
          type: :boolean,
          nullable: true,
          default: false,
          description: 'Set to true when the image was created or edited with AI. The public page then shows the AI disclosure label. Resets to false when the attachment is replaced without passing it again. Default: false.',
          example: false
        },
        _destroy: {
          type: :boolean,
          nullable: true,
          default: false,
          description: 'If true, deletes the current projekt page image. Default: false.',
          example: false
        }
      }
    }.freeze

    # Request body schema for updating projekt page image (flat body, no wrapper)
    PROJEKT_IMAGE_UPDATE_PARAMS = {
      type: :object,
      description: 'Body for updating projekt page image. Provide attachment/title/credits to create/update, or _destroy=true to remove. Defaults: _destroy=false.',
      properties: {
        image: { '$ref' => '#/components/schemas/ImageAttributesApi' }
      },
      required: ['image']
    }.freeze

    # Request body schema: create projekt
    PROJEKT_CREATE_PARAMS = {
      type: :object,
      properties: {
        projekt: {
          type: :object,
          description: 'Projekt data for creation',
          properties: {
            name: { type: :string, description: 'The name or title of the projekt (required)' },
            parent_id: { type: :integer, nullable: true, description: 'ID of the parent projekt if creating a sub-projekt. Omit for top-level projekts.' },
            total_duration_start: { type: :string, format: :date_time, nullable: true, description: 'Project start date (ISO 8601 format). Omit for no start date.' },
            total_duration_end: { type: :string, format: :date_time, nullable: true, description: 'Project end date (ISO 8601 format). Omit for no end date.' },
            show_start_date_in_frontend: { type: :boolean, description: 'Whether to display the start date on the frontend' },
            show_end_date_in_frontend: { type: :boolean, description: 'Whether to display the end date on the frontend' },
            geozone_affiliated: { type: :string, enum: %w[no_affiliation entire_city only_geozones], description: 'Which area the projekt belongs to' },
            color: { type: :string, description: 'Colour of the projekt as a hex code (#rrggbb)', example: '#004a83' },
            icon: { type: :string, description: 'Font Awesome icon name', example: 'tree' },
            registered_address_district_affiliation_ids: { type: :array, items: { type: :integer }, description: 'Registered-address districts the projekt belongs to' },
            translations: Schemas::Miscellaneous.translations_schema(%w[description]),
            order_number: { type: :integer, nullable: true, description: 'Display order among sibling projekts. Lower numbers appear first. Omit for default ordering.' },
            tag_list: { type: :string, nullable: true, description: 'Comma-separated list of tags for categorization (e.g., "environment,infrastructure")' },
            related_sdg_list: { type: :string, nullable: true, description: 'Comma-separated list of related Sustainable Development Goal IDs' },
            landing_page_id: { type: :integer, nullable: true, description: 'ID of the landing page associated with this projekt' },
            geozone_affiliation_ids: { type: :array, items: { type: :integer }, description: 'Array of geographic zone IDs this projekt belongs to' },
            sdg_goal_ids: { type: :array, items: { type: :integer }, description: 'Array of Sustainable Development Goal IDs this projekt aligns with' },
            individual_group_value_ids: { type: :array, items: { type: :integer }, description: 'Array of individual group/demographic IDs with special restrictions or access' },
            map_location_attributes: { '$ref' => '#/components/schemas/MapLocationWriteParams' },
            projekt_manager_assignments_attributes: {
              type: :array,
              description: 'Array of projekt manager role assignments. Omit if no managers need to be assigned.',
              items: {
                type: :object,
                properties: {
                  id: { type: :integer, nullable: true, description: 'ID of existing assignment when updating. Omit for new assignments.' },
                  projekt_manager_id: { type: :integer, description: 'ID of the user to assign as projekt manager' },
                  projekt_id: { type: :integer, description: 'ID of the projekt (set by API)' },
                  permissions: { type: :array, items: { type: :string }, description: 'Array of permission names (e.g., ["admin", "edit", "view"])' }
                }
              }
            },
            content_blocks: {
              type: :array,
              description: <<~DESC.squish,
                Content blocks of the projekt page. Each block is a separate section of the page, shown in array order.
                Split the page into several blocks (e.g. one per heading) instead of putting everything into one block.
                On create, the blocks are created in the given order (any id is ignored) and content_blocks_mode is ignored;
                without content_blocks or with an empty list, create adds one empty block. Every item must be an object; plain strings are rejected.
                On update, what happens is set by content_blocks_mode. Omit content_blocks to leave the blocks unchanged.
                The whole request is atomic: if one block is invalid, nothing is saved and the response is 422
                with errors keyed by "content_blocks[<index>]".
              DESC
              items: { '$ref' => '#/components/schemas/ContentBlockWriteParams' }
            },
            content_blocks_mode: {
              type: :string,
              enum: %w[append prepend upsert replace delete],
              default: 'upsert',
              description: <<~DESC
                How content_blocks is applied on update. Ignored on create.

                - `append`: every item becomes a new block at the bottom of the page (id ignored).
                - `prepend`: every item becomes a new block at the top of the page, in the given order (id ignored).
                - `upsert` (default): an item with id updates that block, an item without id becomes a new block at the bottom. With `position`, the block is moved to that place. Blocks not listed stay unchanged.
                - `replace`: the array becomes the complete, ordered list of blocks. Items with id update those blocks, items without id become new blocks, and every existing block not listed is deleted. An empty array deletes all blocks.
                - `delete`: every item must carry an id; those blocks are deleted. Other fields are ignored.

                Any id that does not belong to this projekt fails the request with 422, and so does a replace or delete that would remove a block whose AI generation is still running.
              DESC
            }
          },
          required: ['name']
        }
      },
      required: ['projekt']
    }.freeze

    # Request body schema: update projekt (same fields as create, all optional)
    PROJEKT_UPDATE_PARAMS = {
      type: :object,
      properties: {
        projekt: {
          type: :object,
          properties: PROJEKT_CREATE_PARAMS[:properties][:projekt][:properties]
        }
      },
      required: ['projekt']
    }.freeze

    # Texts of a phase shown on the public site, in the current language
    PROJEKT_PHASE_TEXT_PROPERTIES = {
      phase_tab_name: { type: :string, nullable: true, description: 'Name of the phase tab. Responses fall back to the phase type when it is empty.', example: 'Ideen sammeln' },
      description: { type: :string, nullable: true, description: 'Description of the phase', example: 'Bring your ideas for the market square.' },
      cta_button_name: { type: :string, nullable: true, description: 'Text of the call-to-action button that opens the phase', example: 'Mitmachen' },
      welcome_text_in_show: { type: :string, nullable: true, description: 'Welcome text shown above the phase content', example: 'Welcome to the proposal phase.' },
      resource_form_title: { type: :string, nullable: true, description: 'Heading of the form for new contributions', example: 'Your proposal' },
      resource_form_intro: { type: :string, nullable: true, description: 'Introduction text above the form for new contributions', example: 'Describe your proposal in a few sentences.' },
      resource_form_title_placeholder: { type: :string, nullable: true, description: 'Placeholder of the title field in the form for new contributions', example: 'Short title' },
      resource_form_description_placeholder: { type: :string, nullable: true, description: 'Placeholder of the description field in the form for new contributions', example: 'What should change?' },
      comment_form_title: { type: :string, nullable: true, description: 'Heading of the comment form', example: 'Your comment' },
      comment_form_button: { type: :string, nullable: true, description: 'Text of the comment form button', example: 'Publish comment' },
      support_button_text: { type: :string, nullable: true, description: 'Text of the support (vote) button', example: 'Support' },
      labels_name: { type: :string, nullable: true, description: 'Name the phase uses for its labels', example: 'Topics' },
      sentiments_name: { type: :string, nullable: true, description: 'Name the phase uses for its sentiments', example: 'Mood' }
    }.freeze

    PROJEKT_PHASE_TYPE_DESCRIPTION = 'The phase type determining what kind of participation or content is available. Regular phases: CommentPhase (discussion/feedback), ProposalPhase (citizen proposals), PointOfInterestPhase (map pins), QuestionPhase (Q&A), VotingPhase (polls/voting), IframePhase (embedded content), BudgetPhase (participatory budgeting), LegislationPhase (texts), FormularPhase (forms/surveys), MitmachboxPhase (Mitmachbox survey). Special phases: EventPhase, MilestonePhase, ProjektNotificationPhase, LivestreamPhase, ArgumentPhase, NewsfeedPhase. DebatePhase is deprecated and only returned for old phases.'

    # ProjektPhase schema definition for OpenAPI/Swagger documentation
    PROJEKT_PHASE_SCHEMA = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'Unique identifier for the projekt phase', example: 1 },
        type: {
          type: :string,
          description: PROJEKT_PHASE_TYPE_DESCRIPTION,
          example: 'ProjektPhase::CommentPhase',
          enum: ProjektPhase::ALL_PHASE_TYPES
        },
        projekt_id: { type: :integer, description: 'ID of the projekt this phase belongs to', example: 1 },
        active: { type: :boolean, description: 'Whether the phase is switched on and allows participation', example: true },
        frontend_visibility: { type: :boolean, description: 'Whether the phase is shown to visitors', example: true },
        given_order: { type: :integer, nullable: true, description: 'Display order among the phases of the projekt. Lower numbers appear first.', example: 1 },
        start_date: { type: :string, format: :date, nullable: true, description: 'First day of the phase. Null means no start restriction.', example: '2024-01-01' },
        end_date: { type: :string, format: :date, nullable: true, description: 'Last day of the phase. Null means no end restriction.', example: '2024-03-31' },
        lock_on: { type: :string, format: :date, nullable: true, description: 'Day from which contributions in the phase can no longer be edited', example: nil },
        geozone_restricted: { type: :string, nullable: true, enum: ['no_restriction', 'only_citizens', 'only_geozones', 'only_streets', nil], description: 'Who may take part: everybody, citizens of the city, residents of geozone_restriction_ids, or residents of registered_address_street_ids', example: 'no_restriction' },
        geozone_restriction_ids: { type: :array, items: { type: :integer }, description: 'Geozones whose residents may take part (geozone_restricted only_geozones)', example: [3] },
        registered_address_district_ids: { type: :array, items: { type: :integer }, description: 'Registered-address districts whose residents may take part', example: [] },
        registered_address_street_ids: { type: :array, items: { type: :integer }, description: 'Registered-address streets whose residents may take part (geozone_restricted only_streets)', example: [] },
        registered_address_districts: {
          type: :array,
          description: 'Registered-address districts whose residents may take part, with their names',
          items: {
            type: :object,
            properties: {
              id: { type: :integer, example: 2 },
              name: { type: :string, example: 'Mitte' }
            }
          }
        },
        registered_address_grouping_restriction: { type: :string, nullable: true, description: 'Key of the registered-address grouping that restricts participation. Empty or no_restriction means none.', example: '' },
        registered_address_grouping_restrictions: {
          type: :object,
          description: 'Allowed values per registered-address grouping key',
          additionalProperties: { type: :array, items: { type: :string } },
          example: {}
        },
        age_range_id: { type: :integer, nullable: true, description: 'Age range participants must be in. Null means no age restriction.', example: nil },
        user_status: { type: :string, nullable: true, enum: ['guest', 'registered', 'verified', nil], description: 'Minimum account status required to take part', example: 'registered' },
        individual_group_values: {
          type: :array,
          description: 'Individual group values participants must have',
          items: {
            type: :object,
            properties: {
              id: { type: :integer, example: 4 },
              name: { type: :string, example: 'Students' }
            }
          }
        },
        settings: {
          type: :array,
          description: 'Settings of the phase. Change them with update_setting or update_settings.',
          items: { '$ref' => '#/components/schemas/ProjektPhaseSetting' }
        },
        comments_count: { type: :integer, nullable: true, description: 'Number of comments in the phase', example: 4 },
        **PROJEKT_PHASE_TEXT_PROPERTIES,
        translations: Schemas::Miscellaneous.translations_schema(PROJEKT_PHASE_TEXT_PROPERTIES.keys.map(&:to_s)),
        mitmachbox_survey_id: { type: :string, nullable: true, description: 'ID of the Mitmachbox survey behind a MitmachboxPhase. Only returned to admin clients; set by the platform, not writable.', example: 'svy_8c1d' },
        created_at: { type: :string, format: :date_time, description: 'Timestamp when the phase was created', example: '2024-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :date_time, description: 'Timestamp when the phase was last modified', example: '2024-01-01T00:00:00Z' }
      },
      required: %w[id phase_tab_name type projekt_id active frontend_visibility translations settings],
      additionalProperties: false
    }.freeze

    # ProjektPhase request schema for create/update operations
    PROJEKT_PHASE_REQUEST_SCHEMA = {
      type: :object,
      properties: {
        type: {
          type: :string,
          example: 'ProjektPhase::CommentPhase',
          enum: ProjektPhase::PROJEKT_PHASES_TYPES,
          description: "#{PROJEKT_PHASE_TYPE_DESCRIPTION} Required on create; ignored on update, a phase keeps its type."
        },
        start_date: {
          type: :string,
          format: :date,
          nullable: true,
          description: 'The date when the phase becomes active and participation begins (YYYY-MM-DD format). If null, the phase can be activated immediately via the active flag. Must be before end_date if both are provided. Used to schedule phases in advance.'
        },
        end_date: {
          type: :string,
          format: :date,
          nullable: true,
          description: 'The date when the phase becomes inactive and participation ends (YYYY-MM-DD format). If null, the phase continues indefinitely until manually deactivated. Must be after start_date if both are provided. After this date, users can no longer submit new content but existing content remains visible.'
        },
        active: {
          type: :boolean,
          description: 'Whether the phase is currently active and allowing participation. When true, users can interact with the phase (submit comments, proposals, vote, etc.) based on other restrictions. When false, the phase is inactive regardless of date settings. Defaults to false if not specified.'
        },
        frontend_visibility: {
          type: :boolean,
          description: 'Whether the phase is visible to users on the frontend interface. When true, the phase appears in navigation tabs and phase listings. When false, the phase is hidden from public view but may still be accessible via direct links or admin interfaces. Useful for preparing phases before public launch. Defaults to true.'
        },
        given_order: {
          type: :integer,
          nullable: true,
          description: 'The display order/position of this phase among other phases in the projekt. Lower numbers appear first in phase navigation and listings. If null, phases are ordered by creation date. Use this to control the sequence in which phases appear to users (e.g., planning phase before voting phase).'
        },
        geozone_restricted: {
          type: :string,
          enum: %w[no_restriction only_citizens only_geozones only_streets],
          description: 'Who may take part: everybody (no_restriction), citizens of the city (only_citizens), residents of the geozones in geozone_restriction_ids (only_geozones), or residents of the streets in registered_address_street_ids (only_streets).'
        },
        age_range_id: {
          type: :integer,
          nullable: true,
          description: 'ID of an age range restriction that limits participation to users within a specific age group. If null, there is no age restriction. Age ranges are predefined categories (e.g., "18-25", "26-35", "65+") used to ensure age-appropriate participation or comply with legal requirements.'
        },
        user_status: {
          type: :string,
          nullable: true,
          description: 'Minimum user status required to participate in this phase. Valid values: "guest" (anyone, including anonymous), "registered" (must be logged in), "verified" (must have verified account). If null, defaults to "registered". Higher verification levels ensure more trusted participation but may reduce engagement.'
        },
        lock_on: {
          type: :string,
          format: :date,
          nullable: true,
          description: 'Date after which the phase becomes locked and no longer editable (YYYY-MM-DD format). After this date, administrators cannot modify phase settings or content, ensuring data integrity for completed phases. Useful for preserving historical records of participation processes. If null, the phase remains editable indefinitely.'
        },
        **PROJEKT_PHASE_TEXT_PROPERTIES.transform_values { |property| property.merge(description: "#{property[:description].delete_suffix(".")}. Written in the current language; use translations for several languages.") },
        translations: Schemas::Miscellaneous.translations_schema(PROJEKT_PHASE_TEXT_PROPERTIES.keys.map(&:to_s)),
        registered_address_grouping_restriction: {
          type: :string,
          nullable: true,
          description: 'Key of the registered-address grouping that restricts participation (e.g. "wahlbezirk"). Empty or "no_restriction" means no restriction. The allowed values per key go into registered_address_grouping_restrictions.'
        },
        registered_address_grouping_restrictions: {
          type: :object,
          nullable: true,
          description: 'Detailed restrictions by registered address grouping as key-value pairs. Key is the grouping type (e.g., "district", "neighborhood", "street"), value is an array of allowed grouping values (e.g., ["District A", "District B"]). Only users whose registered address matches at least one value in each specified grouping can participate. Example: { "district": ["North", "South"], "neighborhood": ["Downtown"] }.',
          additionalProperties: { type: :array, items: { type: :string } }
        },
        individual_group_value_ids: {
          type: :array,
          items: { type: :integer },
          description: 'Array of individual group/demographic value IDs that are allowed to participate in this phase. Individual groups represent demographic segments (e.g., "seniors", "students", "business owners") defined in the system. Only users belonging to at least one of these groups can participate. Empty array means no demographic restriction. Used for targeted engagement campaigns.'
        },
        geozone_restriction_ids: {
          type: :array,
          items: { type: :integer },
          description: 'Array of geographic zone IDs where participation is allowed. Only users whose registered address is in one of these geozones can participate. Requires geozone_restricted to be only_geozones. Geozones represent administrative boundaries (districts, neighborhoods, etc.). Empty array with geozone_restricted=only_geozones means no one can participate. Used for location-based participation initiatives.'
        },
        registered_address_district_ids: {
          type: :array,
          items: { type: :integer },
          description: 'Registered-address districts whose residents may take part. Replaces the current list.'
        },
        registered_address_street_ids: {
          type: :array,
          items: { type: :integer },
          description: 'Registered-address streets whose residents may take part (geozone_restricted only_streets). Replaces the current list.'
        },
        settings_attributes: {
          type: :array,
          description: 'Configuration settings for the phase as an array of setting objects. Settings control phase-specific behaviors and features (e.g., comment sorting, moderation rules, display options). Each setting has a key (identifier) and value (configuration). Common keys: "feature.general.newest_first" (sort comments by newest), "moderation.enabled" (enable moderation), etc. Provide id when updating existing settings, omit for new settings.',
          items: {
            type: :object,
            properties: {
              id: {
                type: :integer,
                nullable: true,
                description: 'ID of the setting when updating an existing setting. Omit this field when creating a new setting. Required when modifying or deleting existing settings.'
              },
              key: {
                type: :string,
                nullable: true,
                description: 'Setting identifier/key that determines which feature or behavior is being configured. Format is typically dot-separated (e.g., "feature.general.newest_first", "moderation.enabled"). Must match a valid setting key for the phase type.'
              },
              value: {
                type: :string,
                nullable: true,
                description: 'The setting value/configuration. Common values: "active", "inactive", "true", "false", or other configuration strings depending on the setting key. Some settings accept numeric or JSON values. Null values may remove the setting depending on context.'
              },
              _destroy: {
                type: :boolean,
                nullable: true,
                description: 'Set to true to delete this setting during update. The setting will be removed from the phase configuration. Only applicable when updating existing settings (id must be provided).'
              }
            }
          }
        }
      }
    }.freeze

    # ProjektPhaseSetting schema definition for OpenAPI/Swagger documentation
    PROJEKT_PHASE_SETTING_SCHEMA = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'Unique identifier for the phase setting', example: 1 },
        key: { type: :string, description: 'Setting identifier that determines which feature or behavior is being configured', example: 'feature.general.newest_first' },
        value: { type: :string, nullable: true, description: 'The setting value (e.g., "active", "inactive", or other configuration values)', example: 'active' }
      },
      required: %w[id key]
    }.freeze

    # Poll schema definition for OpenAPI/Swagger documentation
    POLL_SCHEMA = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'Unique identifier for the poll', example: 1 },
        name: { type: :string, description: 'The name or title of the poll', example: 'Community Vote' },
        summary: { type: :string, nullable: true, description: 'A brief summary of the poll topic or purpose', example: 'Summary' },
        description: { type: :string, nullable: true, description: 'Detailed description of the poll and its context', example: 'Description' },
        closing_note: { type: :string, nullable: true, description: 'Text shown to participants after they finished the poll', example: 'Thank you for taking part!' },
        translations: Schemas::Miscellaneous.translations_schema(%w[name summary description closing_note]),
        starts_at: { type: :string, format: :date_time, nullable: true, description: 'When the poll opens for voting. Null means no start time restriction.', example: '2025-01-01T00:00:00Z' },
        ends_at: { type: :string, format: :date_time, nullable: true, description: 'When the poll closes. Null means the poll never automatically closes.', example: '2025-01-31T23:59:59Z' },
        geozone_restricted: { type: :boolean, nullable: true, description: 'Whether voting in this poll is restricted to specific geographic zones', example: false },
        published: { type: :boolean, nullable: true, description: 'Stored publication flag. Visibility follows the phase (frontend visibility and activity).', example: true },
        live: { type: :boolean, description: 'False while the poll is in test mode: votes cast then are test data and deleted when it goes live (POST /api/polls/{id}/go_live).', example: true },
        wizard_mode: { type: :boolean, description: 'Questions are shown one at a time. Phase setting feature.resource.wizard_mode; change it through the phase settings.', example: true },
        show_on_home_page: { type: :boolean, description: 'Phase setting feature.resource.show_on_home_page. Read-only here.', example: true },
        show_on_index_page: { type: :boolean, description: 'Phase setting feature.resource.show_on_index_page. Read-only here.', example: true },
        show_open_answer_author_name: { type: :boolean, description: 'Phase setting feature.resource.show_open_answer_author_name. Read-only here.', example: false },
        show_summary_instead_of_questions: { type: :boolean, nullable: true, description: 'The poll card shows the summary instead of the question list', example: false },
        image: { '$ref' => '#/components/schemas/ImageResponse' },
        projekt_phase: {
          type: :object,
          description: 'Voting phase the poll belongs to',
          properties: {
            id: { type: :integer },
            title: { type: :string, nullable: true },
            type: { type: :string },
            projekt_id: { type: :integer }
          }
        },
        projekt: {
          type: :object,
          description: 'Projekt the poll belongs to',
          properties: {
            id: { type: :integer },
            title: { type: :string, nullable: true }
          }
        },
        budget_id: { type: :integer, nullable: true, description: 'ID of an associated budget if this poll is part of participatory budgeting. Null if not associated with a budget.', example: 1 },
        created_at: { type: :string, format: :date_time, description: 'Timestamp when the poll was created', example: '2025-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :date_time, description: 'Timestamp when the poll was last modified', example: '2025-01-01T00:00:00Z' },
        geozones: {
          type: :array,
          description: 'List of geographic zones where this poll is available (only present if geozone_restricted is true)',
          items: {
            type: :object,
            properties: {
              id: { type: :integer, description: 'Geographic zone identifier' },
              name: { type: :string, description: 'Geographic zone name' }
            }
          }
        },
        budget: {
          type: :object,
          nullable: true,
          description: 'Associated budget information if this poll is part of participatory budgeting',
          properties: {
            id: { type: :integer, description: 'Budget identifier' },
            name: { type: :string, description: 'Budget name' }
          }
        },
        questions: {
          type: :array,
          description: 'Every question of the poll, nested questions included (see parent_question_id), in display order',
          items: { '$ref' => '#/components/schemas/PollQuestion' }
        }
      },
      required: %w[id name translations live wizard_mode created_at updated_at],
      additionalProperties: false
    }.freeze

    # ProjektEvent schema definition
    PROJEKT_EVENT_SCHEMA = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'Unique identifier for the event', example: 1 },
        title: { type: :string, description: 'The name or title of the event', example: 'Town Hall' },
        description: { type: :string, nullable: true, description: 'Detailed description of the event, its purpose, and agenda', example: 'Discussion on city planning' },
        datetime: { type: :string, format: :date_time, nullable: true, description: 'When the event starts. Null means no specific start time is set.', example: '2025-02-01T18:00:00Z' },
        end_datetime: { type: :string, format: :date_time, nullable: true, description: 'When the event ends. Null means no specific end time is set.', example: '2025-02-01T20:00:00Z' },
        summary: { type: :string, nullable: true, description: 'Short summary or teaser shown in listings', example: 'Quarterly city planning meeting' },
        location: { type: :string, nullable: true, description: 'Physical location or venue where the event takes place. Null for virtual-only events.', example: 'City Hall' },
        weblink: { type: :string, nullable: true, description: 'URL for event registration, livestream, or further information. Null if no link is provided.', example: 'https://example.com/register' },
        url: { type: :string, description: "The event's own page on the participation platform: time, place, registration and the weblink. Use it to link to the event.", example: 'https://beteiligung.example.de/events/1' },
        open_ended: { type: :boolean, nullable: true, description: 'Whether the event has no fixed end time', example: false },
        language: { type: :string, nullable: true, description: 'Primary language of the event (e.g., "de", "en")', example: 'de' },
        projekt_phase_id: { type: :integer, description: 'ID of the projekt phase this event is associated with', example: 10 },
        translations: Schemas::Miscellaneous.translations_schema(%w[title description location]),
        registration_enabled: { type: :boolean, description: 'Whether visitors can register for the event on the site', example: true },
        max_attendees: { type: :integer, nullable: true, description: 'Maximum number of confirmed attendees. Null means unlimited; always null while registration is disabled.', example: 40 },
        registrations: {
          type: :object,
          description: 'Registration counts. Individual registrations are never returned.',
          properties: {
            confirmed_count: { type: :integer, description: 'Confirmed registrations', example: 12 },
            spots_available: { type: :integer, nullable: true, description: 'Places left; null without an attendee limit', example: 28 },
            waitlisted_count: { type: :integer, description: 'Registrations on the waiting list. Only returned to admin clients.', example: 0 },
            pending_confirmation_count: { type: :integer, description: 'Registrations waiting for email confirmation. Only returned to admin clients.', example: 2 }
          },
          required: %w[confirmed_count spots_available],
          additionalProperties: false
        },
        confirmation_email_text: { type: :string, nullable: true, description: 'Text of the email confirming a registration. Only returned to admin clients.', example: 'Sie sind angemeldet.' },
        waitlist_email_text: { type: :string, nullable: true, description: 'Text of the email for registrations on the waiting list. Only returned to admin clients.', example: 'Sie stehen auf der Warteliste.' },
        accessibility: {
          type: :object,
          description: 'Accessibility features available at the event',
          properties: {
            wheelchair_accessible: { type: :boolean, nullable: true },
            accessible_toilet: { type: :boolean, nullable: true },
            disabled_parking_nearby: { type: :boolean, nullable: true },
            tactile_guidance_systems: { type: :boolean, nullable: true },
            induction_loop_available: { type: :boolean, nullable: true },
            assistance_dogs_welcome: { type: :boolean, nullable: true },
            sign_language_interpreter: { type: :boolean, nullable: true }
          },
          additionalProperties: false
        },
        projekt_phase: { '$ref' => '#/components/schemas/ProjektPhaseReference' },
        projekt: { '$ref' => '#/components/schemas/ProjektReference' },
        image: { '$ref' => '#/components/schemas/ImageResponse' },
        created_at: { type: :string, format: :date_time, description: 'Timestamp when the event was created', example: '2025-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :date_time, description: 'Timestamp when the event was last modified', example: '2025-01-01T00:00:00Z' }
      },
      required: %w[id title url created_at updated_at translations registration_enabled registrations],
      additionalProperties: false
    }.freeze

    # ProjektNotification schema definition
    PROJEKT_NOTIFICATION_SCHEMA = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'Unique identifier for the notification', example: 1 },
        title: { type: :string, description: 'The notification headline or subject line', example: 'Update' },
        body: { type: :string, nullable: true, description: 'The full text content of the notification message', example: 'We have news' },
        projekt_phase_id: { type: :integer, description: 'ID of the projekt phase this notification is associated with', example: 10 },
        projekt_phase: { '$ref' => '#/components/schemas/ProjektPhaseReference' },
        projekt: { '$ref' => '#/components/schemas/ProjektReference' },
        created_at: { type: :string, format: :date_time, description: 'Timestamp when the notification was created', example: '2025-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :date_time, description: 'Timestamp when the notification was last modified', example: '2025-01-01T00:00:00Z' }
      },
      required: %w[id title created_at updated_at],
      additionalProperties: false
    }.freeze

    # ContentBlock schema definition for OpenAPI/Swagger documentation
    CONTENT_BLOCK_SCHEMA = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'Unique identifier for the content block', example: 1 },
        name: { type: :string, description: 'Block type. Always "custom" for projekt page blocks.', example: 'custom' },
        key: { type: :string, description: 'Internal unique key of the block', example: 'projekt_content_block_1_1_1704067200' },
        body: { type: :string, nullable: true, description: 'The HTML content of the block. Blocks are written and shown in the instance default language only (see locale).', example: '<h2>Introduction</h2><p>This is the content of the block.</p>' },
        locale: { type: :string, description: 'Language the block is written in: always the instance default language', example: 'de' },
        projekt_id: { type: :integer, nullable: true, description: 'ID of the projekt this block belongs to', example: 1 },
        position: { type: :integer, nullable: true, description: 'The display order of this block. Lower numbers appear first.', example: 1 },
        visible: { type: :boolean, description: 'Whether the block is switched on. A switched-off block is never shown to visitors.', example: true },
        visible_from: { type: :string, format: :date_time, nullable: true, description: 'The block is shown to visitors from this time on. Null means no start restriction.', example: nil },
        visible_until: { type: :string, format: :date_time, nullable: true, description: 'The block is shown to visitors until this time. Null means no end restriction.', example: nil },
        margin_bottom: { type: :integer, nullable: true, description: 'Space below the block in pixels', example: 20 },
        created_at: { type: :string, format: :datetime, description: 'Timestamp when the content block was created', example: '2024-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :datetime, description: 'Timestamp when the content block was last modified', example: '2024-01-01T00:00:00Z' }
      },
      required: %w[id position],
      additionalProperties: false
    }.freeze

    PROJEKT_LABEL_SCHEMA = {
      type: :object,
      description: 'A label contributions in the phase can carry (proposals, budget investments)',
      properties: {
        id: { type: :integer, description: 'Unique identifier for the label', example: 7 },
        projekt_phase_id: { type: :integer, description: 'ID of the phase the label belongs to', example: 12 },
        name: { type: :string, nullable: true, description: 'Name of the label in the current language', example: 'Verkehr' },
        color: { type: :string, nullable: true, description: 'Colour of the label as a hex code', example: '#e65100' },
        icon: { type: :string, nullable: true, description: 'Font Awesome icon name of the label', example: 'bicycle' },
        masterportal_collection_id: { type: :integer, nullable: true, description: 'Masterportal collection the label was imported from. Null for labels created by staff.', example: nil },
        translations: Schemas::Miscellaneous.translations_schema(%w[name]),
        created_at: { type: :string, format: :date_time, example: '2024-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :date_time, example: '2024-01-01T00:00:00Z' }
      },
      required: %w[id projekt_phase_id name translations],
      additionalProperties: false
    }.freeze

    SENTIMENT_SCHEMA = {
      type: :object,
      description: 'A sentiment contributions in the phase can carry (proposals, budget investments)',
      properties: {
        id: { type: :integer, description: 'Unique identifier for the sentiment', example: 3 },
        projekt_phase_id: { type: :integer, description: 'ID of the phase the sentiment belongs to', example: 12 },
        name: { type: :string, nullable: true, description: 'Name of the sentiment in the current language', example: 'Zustimmung' },
        color: { type: :string, nullable: true, description: 'Colour of the sentiment as a hex code; contributions with this sentiment use it on the map', example: '#2e7d32' },
        translations: Schemas::Miscellaneous.translations_schema(%w[name]),
        created_at: { type: :string, format: :date_time, example: '2024-01-01T00:00:00Z' },
        updated_at: { type: :string, format: :date_time, example: '2024-01-01T00:00:00Z' }
      },
      required: %w[id projekt_phase_id name translations],
      additionalProperties: false
    }.freeze

    MASTERPORTAL_COLLECTION_SCHEMA = {
      type: :object,
      description: 'A Masterportal layer imported into the phase. Import state and errors are not returned.',
      properties: {
        id: { type: :integer, description: 'Unique identifier for the collection', example: 4 },
        projekt_phase_id: { type: :integer, description: 'ID of the phase the collection belongs to', example: 12 },
        collection_id: { type: :string, description: 'ID of the layer in the Masterportal', example: 'trinkbrunnen' },
        name: { type: :string, nullable: true, description: 'Name of the collection', example: 'Trinkbrunnen' },
        source: { type: :string, enum: %w[geoserver file], description: 'Where the features come from: a GeoServer endpoint or an uploaded GeoJSON file', example: 'geoserver' },
        icon_url: { type: :string, nullable: true, description: 'URL of the icon the collection uses on the map', example: 'https://geo.example.org/icons/brunnen.svg' },
        feature_color: { type: :string, nullable: true, description: 'Colour of the features as a hex code', example: '#0277bd' },
        contains_shapes: { type: :boolean, description: 'Whether the collection holds areas (polygons) rather than points', example: false },
        has_default_icon_pins: { type: :boolean, description: 'Whether the pins use the default icon', example: true },
        last_imported_at: { type: :string, format: :date_time, nullable: true, description: 'When the features were last imported', example: '2024-03-01T08:00:00Z' },
        endpoint_url: { type: :string, nullable: true, description: 'GeoServer URL the features are imported from. Only returned to admin clients.', example: 'https://geo.example.org/wfs' },
        create_domain_records: { type: :boolean, description: 'Whether imported features become contributions of the phase. Only returned to admin clients.', example: false }
      },
      required: %w[id projekt_phase_id collection_id source contains_shapes has_default_icon_pins],
      additionalProperties: false
    }.freeze

    # Request schema for one item of projekt[content_blocks]
    CONTENT_BLOCK_WRITE_PARAMS = {
      type: :object,
      properties: {
        id: { type: :integer, description: 'ID of an existing block of this projekt. Used by the upsert, replace and delete modes; ignored on create and by append/prepend.', example: 12 },
        body: { type: :string, description: 'HTML content of the block. New blocks without a body start empty.', example: '<h2>Background</h2><p>Why this projekt exists.</p>' },
        visible: { type: :boolean, description: 'Switch the block on or off. New blocks are on by default.', example: true },
        visible_from: { type: :string, format: :date_time, nullable: true, description: 'Show the block to visitors from this time on. Send null to remove the start restriction.', example: nil },
        visible_until: { type: :string, format: :date_time, nullable: true, description: 'Show the block to visitors until this time. Must not be before visible_from. Send null to remove the end restriction.', example: nil },
        margin_bottom: { type: :integer, description: 'Space below the block in pixels (default 20, minimum 15: lower values are raised to 15)', example: 20 },
        position: { type: :integer, minimum: 1, description: 'upsert mode only: move the block to this place (1 = top). Other blocks shift down. A position past the last block moves it to the bottom.', example: 1 }
      }
    }.freeze

    # All schemas combined for easy reference in swagger_helper
    def self.all
      {
        Projekt: PROJEKT_SCHEMA,
        Image: IMAGE_SCHEMA,
        ImageAttributesApi: IMAGE_ATTRIBUTES_API_SCHEMA,
        ProjektImageUpdateParams: PROJEKT_IMAGE_UPDATE_PARAMS,
        ProjektCreateParams: PROJEKT_CREATE_PARAMS,
        ProjektUpdateParams: PROJEKT_UPDATE_PARAMS,
        ProjektPhase: PROJEKT_PHASE_SCHEMA,
        ProjektPhaseRequestParams: PROJEKT_PHASE_REQUEST_SCHEMA,
        ContentBlock: CONTENT_BLOCK_SCHEMA,
        ContentBlockWriteParams: CONTENT_BLOCK_WRITE_PARAMS,
        ProjektLabel: PROJEKT_LABEL_SCHEMA,
        Sentiment: SENTIMENT_SCHEMA,
        MasterportalCollection: MASTERPORTAL_COLLECTION_SCHEMA,
        ProjektPhaseSetting: PROJEKT_PHASE_SETTING_SCHEMA,
        Poll: POLL_SCHEMA,
        ProjektEvent: PROJEKT_EVENT_SCHEMA,
        ProjektNotification: PROJEKT_NOTIFICATION_SCHEMA
      }
    end
  end
end

