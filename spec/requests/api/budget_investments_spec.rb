# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'Budget Investments API', type: :request, openapi_spec: 'v1/swagger.yaml' do
  let!(:api_client) { create_api_client }
  let(:Authorization) { "Bearer #{api_client.access_token}" }

  def create_minimal_prereqs
    geozone = Geozone.create!(name: "Zone #{SecureRandom.hex(2)}")
    user = User.create!(
      username: "user_#{SecureRandom.hex(4)}",
      email: "u_#{SecureRandom.hex(4)}@example.com",
      password: 'Password1!',
      geozone: geozone,
      terms_data_storage: '1',
      terms_data_protection: '1',
      terms_general: '1'
    )
    budget = Budget.create!(name: "Test Budget #{SecureRandom.hex(2)}", currency_symbol: '€')
    group = budget.create_group!(name: "Group #{SecureRandom.hex(2)}")
    heading = group.create_heading!(
      name: "Heading #{SecureRandom.hex(2)}",
      price: 1000000,
      allow_custom_content: true
    )
    [user, budget, heading]
  end

  def create_investment_for_valuation(**attributes)
    author, budget, heading = create_minimal_prereqs

    Budget::Investment.create!(
      author: author,
      heading: heading,
      budget: budget,
      resource_terms: true,
      title: 'Investment under review',
      description: 'Investment description',
      **attributes
    )
  end

  path '/api/budgets/{budget_id}/investments' do
    parameter name: :budget_id, in: :path, type: :integer, description: 'Budget ID'

    get 'List budget investments' do
      tags 'Budget Investments'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve all budget investments (project proposals) for a specific participatory budget. Investments can be filtered by category (heading/group), feasibility status, selection status, and sorted by various criteria. Filters and sorting apply to the whole list before it is paginated, so every page is full and in order. Returns paginated results with voting/support information.#{ApiAccessRequirements::GET_READ_ONLY}"
      parameter name: :page, in: :query, type: :integer, required: false, description: 'Pagination page number (**default:** 1)'
      parameter name: :per_page, in: :query, type: :integer, required: false, description: 'Number of items per page (**default:** 500, max: 2000)'
      parameter name: :heading_id, in: :query, type: :integer, required: false, description: 'Filter results to investments in a specific category heading'
      parameter name: :group_id, in: :query, type: :integer, required: false, description: 'Filter results to investments in a specific category group'
      parameter name: :feasibility, in: :query, type: :string, required: false, description: 'Filter by feasibility assessment: "feasible" (includes "feasible_with_changes"), "feasible_with_changes", "unfeasible", or "undecided". Read-only clients: "undecided" until the valuation is finished'
      parameter name: :selected, in: :query, type: :string, required: false, description: 'Filter by selection status: "true" for selected investments, "false" for unselected'
      parameter name: :order, in: :query, type: :string, required: false, description: 'Sort by: "id" (**default**, highest id first), "supports" (vote count), "confidence_score", "price", "ballots", or "newest". Ties are broken by id, highest first.'

      response '200', 'budget investments sorted before pagination' do
        let(:investment_setup) { create_minimal_prereqs }
        let(:budget_id) { investment_setup[1].id }
        let(:order) { 'supports' }
        let(:per_page) { 2 }

        before do
          author, budget, heading = investment_setup

          [5, 1, 9].each do |supports|
            Budget::Investment.create!(
              author: author,
              heading: heading,
              budget: budget,
              resource_terms: true,
              title: "Investment with #{supports} supports",
              description: 'Investment description'
            ).update_column(:cached_votes_up, supports)
          end
        end

        run_test! do |response|
          titles = JSON.parse(response.body)['data']['budget_investments'].map { |investment| investment['title'] }

          expect(titles).to eq(['Investment with 9 supports', 'Investment with 5 supports'])
        end
      end

      response '200', 'budget investments found and returned' do
        let(:budget_id) do
          _user, budget, heading = create_minimal_prereqs
          2.times do |i|
            investment = Budget::Investment.new(
              author: api_client.user,
              heading: heading,
              budget: budget,
              resource_terms: true,
              title: "Investment #{i}",
              description: "Description for investment #{i}"
            )
            investment.save!
          end
          budget.id
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investments: { type: :array, items: { '$ref' => '#/components/schemas/BudgetInvestment' } }
                   },
                   required: ['budget_investments']
                 },
                 pagination: { type: :object }
               },
               required: ['data']

        run_test!
      end

      response '200', 'budget investments found with public_data access' do
        let(:budget_id) do
          api_client.update!(access_level: :public_data)
          _user, budget, heading = create_minimal_prereqs
          budget.update!(projekt_phase: create_projekt_phase('ProjektPhase::BudgetPhase'))
          2.times do |i|
            investment = Budget::Investment.new(
              author: api_client.user,
              heading: heading,
              budget: budget,
              resource_terms: true,
              title: "Investment #{i}",
              description: "Description for investment #{i}"
            )
            investment.save!
          end
          budget.id
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investments: { type: :array, items: { '$ref' => '#/components/schemas/BudgetInvestment' } }
                   },
                   required: ['budget_investments']
                 },
                 pagination: { type: :object }
               },
               required: ['data']

        run_test!
      end

      unauthorized_response { let(:budget_id) { 1 } }
    end

    post 'Create a budget investment' do
      tags 'Budget Investments'
      consumes 'application/json'
      produces 'application/json'
      security [bearer_auth: []]
      description "Submit a new budget investment (project proposal) to a specific budget. Investments must be assigned to a category heading and include title, description, and estimated budget/price. Supports video attachments, geographic location mapping, multilingual descriptions, image attachments for project visualization, and tagging. Requires acceptance of terms. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      parameter name: :budget_investment, in: :body, description: 'Budget investment submission with required heading ID, title, description, and terms acceptance. Optional image attachment for project visualization.', schema: {
        type: :object,
        properties: {
          budget_investment: {
            type: :object,
            properties: {
              heading_id: { type: :integer, description: 'Category heading ID where the investment belongs (required). Defines the project category and budget allocation.' },
              title: { type: :string, description: 'Project title/name (required). Concise name visible to voters.' },
              description: { type: :string, description: 'Detailed project description (required). Explains the investment and its benefits.' },
              video_url: { type: :string, nullable: true, description: 'Optional URL to a demonstration or explanation video. Supports YouTube, Vimeo, etc.' },
              on_behalf_of: { type: :string, nullable: true, description: 'Optional: Organization or group name if the proposal is made on behalf of an entity rather than an individual.' },
              resource_terms: { type: :boolean, description: 'Must be true. Confirms the submitter accepts the terms and conditions.' },
              price: { type: :number, nullable: true, description: 'Estimated budget/cost for the investment in the budget\'s currency.' },
              feasibility: { type: :string, enum: %w[feasible feasible_with_changes unfeasible undecided], description: 'Admin feasibility assessment (admin only). Set to "feasible" (can be completed), "feasible_with_changes" (can be completed with changes by the administration, described in the valuator explanation), "unfeasible" (cannot be done), or "undecided" (still evaluating).' },
              valuator_explanation: { type: :string, nullable: true, description: 'Admin-only: Explanation of the feasibility assessment, shown on the public proposal page. HTML, stored as-is like the /adm feasibility editor (e.g. "<p>Does not meet the criteria because ...</p>"). Required when feasibility is "unfeasible" or "feasible_with_changes" and valuation_finished is true; can be sent in the same request.' },
              review_result: { type: :string, nullable: true, description: 'Admin-only: Review result of the administration, shown on the public proposal page with a heading of its own, separate from valuator_explanation. HTML, stored as-is.' },
              valuation_finished: { type: :boolean, nullable: true, description: 'Admin-only: Whether feasibility assessment is complete' },
              selected: { type: :boolean, nullable: true, description: 'Admin-only: Whether this investment is selected as a winner' },
              visible_to_valuators: { type: :boolean, nullable: true, description: 'Admin-only: Whether this investment is visible to valuators during the assessment phase' },
              **Schemas::Budgets::BUDGET_INVESTMENT_WRITE_PROPERTIES,
              **Schemas::Miscellaneous::EXTERNAL_REFERENCE_WRITE_PROPERTIES,
              image_attributes: {
                type: :object,
                nullable: true,
                description: 'Optional: Image to visualize the investment project (rendering, photo, diagram, etc.). Upload as base64-encoded data. Recommended for presenting visual evidence or demonstrating the project concept.',
                properties: {
                  id: { type: :integer, nullable: true },
                  title: { type: :string, nullable: true, description: 'Image caption, alt text, or brief description. Used for accessibility and displayed with the image. Helps visually-impaired users understand the image content.' },
                  attachment: { type: :string, nullable: true, description: 'Base64-encoded image file. Required when adding a new image. Supported formats: JPEG, PNG, GIF, WebP (recommended max 5MB for optimal performance).' },
                  cached_attachment: { type: :string, nullable: true },
                  credits: { type: :string, nullable: true, description: 'Image source attribution, photographer/artist name, or copyright information. Displayed with the image to give proper credit.' },
                  ai_generated: { type: :boolean, nullable: true, description: 'Set to true when the image was created or edited with AI; the public page then shows the AI disclosure label' },
                  user_id: { type: :integer, nullable: true },
                  _destroy: { type: :boolean, nullable: true, description: 'Set to true to remove the current image from the budget investment. Does not affect other investment properties.' }
                }
              },
              documents_attributes: {
                type: :array,
                nullable: true,
                description: 'Array of document attachments (PDFs, Word docs, spreadsheets, etc.) to support the investment proposal. New documents are attributed to the content author of the API client; the author cannot be set or changed via the API. Upload each file as base64, bare or as a data URI (data:application/pdf;base64,...); invalid base64 returns 422. Returned documents carry a download url.',
                items: {
                  type: :object,
                  properties: {
                    id: { type: :integer, nullable: true },
                    title: { type: :string, nullable: true, description: 'Document title or filename' },
                    attachment: { type: :string, nullable: true, description: 'Base64-encoded document file. Supported formats: PDF, DOC, DOCX, XLS, XLSX, etc.' },
                    cached_attachment: { type: :string, nullable: true },
                    _destroy: { type: :boolean, nullable: true, description: 'Set to true to remove this document' }
                  }
                }
              },
              tag_list: {
                type: :array,
                items: { type: :string },
                description: 'Optional: Comma-separated or array of tags for categorization and searching.'
              }
            },
            required: %w[heading_id title description resource_terms]
          }
        },
        required: ['budget_investment']
      }

      response '201', 'budget investment created with an external reference and texts in two languages' do
        let(:budget_id) { Budget.create!(name: 'Test Budget', currency_symbol: '€').id }
        let(:budget) { Budget.find(budget_id) }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }

        let(:budget_investment) do
          {
            budget_investment: {
              heading_id: heading.id,
              external_source: 'stadtportal',
              external_id: 'A-1042',
              translations: {
                de: { title: 'Neue Bänke im Park', description: 'Zehn Bänke entlang des Weges' },
                en: { title: 'New park benches', description: 'Ten benches along the path' }
              },
              implementation_performer: 'city',
              user_cost_estimate: '5.000 €'
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test! do |response|
          investment_data = JSON.parse(response.body)['data']['budget_investment']

          expect(investment_data['external_source']).to eq('stadtportal')
          expect(investment_data['external_id']).to eq('A-1042')
          expect(investment_data['translations']['de']['title']).to eq('Neue Bänke im Park')
          expect(investment_data['implementation_performer']).to eq('city')
        end
      end

      response '422', 'external id already used in the budget' do
        let(:budget_id) { Budget.create!(name: 'Test Budget', currency_symbol: '€').id }
        let(:budget) { Budget.find(budget_id) }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }

        before do
          budget.investments.create!(
            heading: heading,
            author: api_client.content_author,
            resource_terms: true,
            title: 'Synced before',
            description: 'Synced before',
            external_source: 'stadtportal',
            external_id: 'A-1042'
          )
        end

        let(:budget_investment) do
          {
            budget_investment: {
              heading_id: heading.id,
              title: 'Synced again',
              description: 'Synced again',
              external_source: 'stadtportal',
              external_id: 'A-1042'
            }
          }
        end

        run_test! do
          expect(budget.investments.where(external_id: 'A-1042').count).to eq(1)
        end
      end

      response '201', 'budget investment created' do
        let(:budget_id) { Budget.create!(name: 'Test Budget', currency_symbol: '€').id }
        let(:budget) { Budget.find(budget_id) }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }

        let(:budget_investment) do
          {
            budget_investment: {
              heading_id: heading.id,
              title: 'New Budget Investment',
              description: 'A meaningful description for the investment',
              resource_terms: true
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test!
      end

      response '422', 'invalid request' do
        let(:budget_id) { Budget.create!(name: 'Test Budget', currency_symbol: '€').id }
        let(:budget_investment) do
          {
            budget_investment: {
              title: '',
              description: ''
            }
          }
        end

        before do
          allow_any_instance_of(Budget::Investment).to receive(:save).and_return(false)
          errors_mock = double('errors').as_null_object
          allow(errors_mock).to receive(:full_messages).and_return(['Title can\'t be blank'])
          allow_any_instance_of(Budget::Investment).to receive(:errors).and_return(errors_mock)
        end

        schema type: :object,
               properties: {
                 error: {
                   type: :object,
                   properties: {
                     messages: { type: :array, items: { type: :string } }
                   }
                 }
               }

        run_test!
      end

      response '400', 'empty request body' do
        let(:budget_id) { Budget.create!(name: 'Test Budget', currency_symbol: '€').id }
        let(:budget_investment) { {} }

        schema ApiResponseExamples::ERROR_SCHEMA

        run_test! do |response|
          error = JSON.parse(response.body)['error']

          expect(error['type']).to eq('bad_request')
          expect(error['messages']).to eq(["The request body must contain a non-empty 'budget_investment' object."])
        end
      end

      response '403', 'forbidden - admin access required' do
        let(:budget_id) do
          api_client.update!(access_level: :public_data)
          Budget.create!(name: 'Test Budget', currency_symbol: '€').id
        end
        let(:budget) { Budget.find(budget_id) }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }

        let(:budget_investment) do
          {
            budget_investment: {
              heading_id: heading.id,
              title: 'New Budget Investment',
              description: 'A meaningful description for the investment',
              resource_terms: true
            }
          }
        end

        schema type: :object,
               properties: {
                 error: {
                   type: :object,
                   properties: {
                     type: { type: :string },
                     messages: { type: :array, items: { type: :string } }
                   }
                 }
               }

        run_test! do |response|
          data = JSON.parse(response.body)
          expect(data['error']['type']).to eq('forbidden')
        end
      end

      response '201', 'budget investment created with base64 image' do
        let(:budget_id) { Budget.create!(name: 'Test Budget', currency_symbol: '€').id }
        let(:budget) { Budget.find(budget_id) }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }

        let(:budget_investment) do
          {
            budget_investment: {
              heading_id: heading.id,
              title: 'New Budget Investment',
              description: 'A meaningful description for the investment',
              resource_terms: true,
              image_attributes: {
                attachment: base64_fixture('clippy.png'),
                title: 'Investment Cover Image'
              }
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test! do |response|
          data = JSON.parse(response.body)
          expect(data['data']['budget_investment']).to be_present
          expect(response.status).to eq(201)
        end
      end

      unauthorized_response { let(:budget_id) { 1 } }
    end
  end

  path '/api/budget_investments' do
    get 'List all budget investments' do
      tags 'Budget Investments'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve all budget investments across all budgets. Includes investment details (title, description, status, cost) and voting/support statistics. Useful for global investment tracking and analytics.#{ApiAccessRequirements::GET_READ_ONLY}"
      parameter name: :page, in: :query, type: :integer, description: 'Pagination page number (**default:** 1)', required: false
      parameter name: :per_page, in: :query, type: :integer, description: 'Number of items per page (**default:** 500, max: 2000)', required: false

      response '200', 'budget investments found and returned' do
        before do
          _user1, budget1, heading1 = create_minimal_prereqs
          _user2, budget2, heading2 = create_minimal_prereqs

          Budget::Investment.create!(
            author: api_client.user,
            heading: heading1,
            budget: budget1,
            resource_terms: true,
            title: 'Investment 1',
            description: 'Description for investment 1'
          )

          Budget::Investment.create!(
            author: api_client.user,
            heading: heading2,
            budget: budget2,
            resource_terms: true,
            title: 'Investment 2',
            description: 'Description for investment 2'
          )
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investments: {
                       type: :array,
                       items: { '$ref' => '#/components/schemas/BudgetInvestment' }
                     }
                   },
                   required: ['budget_investments']
                 },
                 pagination: Schemas::Miscellaneous::PAGINATION_RESPONSE_SCHEMA
               },
               required: ['data']

        run_test!
      end

      unauthorized_response
    end
  end

  path '/api/investments/{id}' do
    parameter name: :id, in: :path, type: :integer, description: 'Budget Investment ID'

    get 'Retrieve a budget investment' do
      tags 'Budget Investments'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve a single budget investment by ID with full details. Returns project information, feasibility assessment, admin valuation status, voting statistics, and selected status.#{ApiAccessRequirements::GET_READ_ONLY}"

      response '200', 'budget investment found and returned' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:budget_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Test Investment',
            description: 'Test Description'
          )
          investment.save!
          investment
        end
        let(:id) { budget_investment.id }

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test!
      end

      response '404', 'budget investment not found' do
        let(:id) { 999999 }
        run_test!
      end

      response '200', 'budget investment found with public_data access' do
        let(:budget) do
          Budget.create!(
            name: 'Test Budget',
            currency_symbol: '€',
            projekt_phase: create_projekt_phase('ProjektPhase::BudgetPhase')
          )
        end
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:budget_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Test Investment',
            description: 'Test Description'
          )
          investment.save!
          investment
        end
        let(:id) { budget_investment.id }
        before do
          api_client.update!(access_level: :public_data)
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test!
      end

      unauthorized_response { let(:id) { 1 } }
    end

    patch 'Update a budget investment' do
      tags 'Budget Investments'
      consumes 'application/json'
      produces 'application/json'
      security [bearer_auth: []]
      description "Update a budget investment details. Allows editing project information, admin feasibility assessment, selection status, or image. Can add, replace, or remove the investment image. Admin-only: can set feasibility status, the valuator explanation, valuation completion, and mark as selected. The full criteria check (feasibility, explanation, valuation_finished) works in a single request. Like the /adm feasibility form, a request that sets feasibility or valuation_finished emails the author once when the valuation is finished as feasible, feasible with changes or unfeasible. All fields are optional - only provide fields to change. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      parameter name: :budget_investment, in: :body, description: 'Investment attributes to update (title, description, price, feasibility, valuator explanation, selection status, image, translations). Any field not provided remains unchanged.', schema: {
        type: :object,
        properties: {
          budget_investment: {
            type: :object,
            properties: {
              title: { type: :string, nullable: true, description: 'Project title' },
              description: { type: :string, nullable: true, description: 'Project description' },
              video_url: { type: :string, nullable: true, description: 'URL to demonstration or explanation video' },
              on_behalf_of: { type: :string, nullable: true, description: 'Organization or group name if applicable' },
              price: { type: :number, nullable: true, description: 'Estimated project cost in budget currency' },
              feasibility: { type: :string, enum: %w[feasible feasible_with_changes unfeasible undecided], description: 'Admin feasibility assessment (admin only). Set to "feasible" (can be completed), "feasible_with_changes" (can be completed with changes by the administration, described in the valuator explanation), "unfeasible" (cannot be done), or "undecided" (still evaluating).' },
              valuator_explanation: { type: :string, nullable: true, description: 'Admin-only: Explanation of the feasibility assessment, shown on the public proposal page. HTML, stored as-is like the /adm feasibility editor (e.g. "<p>Does not meet the criteria because ...</p>"). Required when feasibility is "unfeasible" or "feasible_with_changes" and valuation_finished is true; can be sent in the same request.' },
              review_result: { type: :string, nullable: true, description: 'Admin-only: Review result of the administration, shown on the public proposal page with a heading of its own, separate from valuator_explanation. HTML, stored as-is.' },
              valuation_finished: { type: :boolean, nullable: true, description: 'Admin-only: Whether feasibility assessment is complete' },
              selected: { type: :boolean, nullable: true, description: 'Admin-only: Whether this investment is selected as a winner' },
              visible_to_valuators: { type: :boolean, nullable: true, description: 'Admin-only: Whether this investment is visible to valuators during the assessment phase' },
              **Schemas::Budgets::BUDGET_INVESTMENT_WRITE_PROPERTIES,
              image_attributes: {
                type: :object,
                nullable: true,
                description: 'Update, replace, or remove the investment image. Attach a new image (base64-encoded), update metadata (title/credits), or set _destroy=true to remove. All fields are optional.',
                properties: {
                  id: { type: :integer, nullable: true },
                  title: { type: :string, nullable: true, description: 'Updated image caption or alt text. Improves accessibility by describing the image content for screen readers.' },
                  attachment: { type: :string, nullable: true, description: 'Base64-encoded image file to replace current image. Supported formats: JPEG, PNG, GIF, WebP (recommended max 5MB). Omit to keep existing image.' },
                  cached_attachment: { type: :string, nullable: true },
                  credits: { type: :string, nullable: true, description: 'Updated image source attribution, photographer/artist name, or copyright notice. Properly credits original creators.' },
                  ai_generated: { type: :boolean, nullable: true, description: 'Set to true when the image was created or edited with AI; the public page then shows the AI disclosure label' },
                  user_id: { type: :integer, nullable: true },
                  _destroy: { type: :boolean, nullable: true, description: 'Set to true to remove the image entirely from the budget investment while preserving the investment text and other properties.' }
                }
              },
              documents_attributes: {
                type: :array,
                nullable: true,
                description: 'Update document attachments. Add new documents, update existing ones (provide id), or remove documents (set _destroy=true). New documents are attributed to the content author of the API client; the author cannot be set or changed via the API. Upload each file as base64, bare or as a data URI (data:application/pdf;base64,...); invalid base64 returns 422. Returned documents carry a download url.',
                items: {
                  type: :object,
                  properties: {
                    id: { type: :integer, nullable: true, description: 'ID of existing document when updating. Omit for new documents.' },
                    title: { type: :string, nullable: true, description: 'Document title or filename' },
                    attachment: { type: :string, nullable: true, description: 'Base64-encoded document file. Supported formats: PDF, DOC, DOCX, XLS, XLSX, etc.' },
                    cached_attachment: { type: :string, nullable: true },
                    _destroy: { type: :boolean, nullable: true, description: 'Set to true to remove this document' }
                  }
                }
              },
              tag_list: {
                type: :array,
                items: { type: :string },
                description: 'Tags for categorization'
              }
            }
          }
        }
      }

      response '200', 'budget investment updated successfully' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:existing_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Original Investment',
            description: 'Original Description'
          )
          investment.save!
          investment
        end
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              description: 'Updated description'
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test!
      end

      response '200', 'winner kept when incompatible is changed in the same request' do
        let(:existing_investment) do
          create_investment_for_valuation(
            feasibility: 'feasible',
            valuation_finished: true,
            selected: true,
            valuator_explanation: '<p>Machbar</p>'
          )
        end
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              incompatible: false,
              winner: true,
              physical_votes: 12,
              price_explanation: 'Laut Kostenschätzung',
              translations: {
                de: { title: 'Bänke im Park', description: 'Zehn Bänke entlang des Weges' },
                en: { title: 'Benches in the park' }
              }
            }
          }
        end

        before { existing_investment.update_column(:incompatible, true) }

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test! do |response|
          investment_data = JSON.parse(response.body)['data']['budget_investment']

          expect(investment_data['winner']).to be(true)
          expect(investment_data['incompatible']).to be(false)
          expect(investment_data['physical_votes']).to eq(12)
          expect(investment_data['price_explanation']).to eq('Laut Kostenschätzung')
          expect(investment_data['translations']['en']['title']).to eq('Benches in the park')
          expect(existing_investment.reload.winner).to be(true)
        end
      end

      response '200', 'criteria check completed with explanation in one request' do
        let(:existing_investment) { create_investment_for_valuation }
        let(:id) { existing_investment.id }
        let(:explanation) { '<p>Does not meet the criteria.</p>' }
        let(:budget_investment) do
          {
            budget_investment: {
              feasibility: 'unfeasible',
              valuator_explanation: explanation,
              valuation_finished: true
            }
          }
        end

        before do
          allow(Mailer).to receive(:budget_investment_unfeasible).and_call_original
        end

        run_test! do |response|
          data = JSON.parse(response.body)
          existing_investment.reload

          expect(data['data']['budget_investment']['valuator_explanation']).to eq(explanation)
          expect(existing_investment.valuator_explanation).to eq(explanation)
          expect(existing_investment).to be_unfeasible
          expect(existing_investment.valuation_finished).to be(true)
          expect(existing_investment.email_on_feasibility_sent_at).to be_present
          expect(Mailer).to have_received(:budget_investment_unfeasible).with(existing_investment)
        end
      end

      response '200', 'review result set beside the explanation of the criteria check' do
        let(:existing_investment) { create_investment_for_valuation }
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          { budget_investment: { valuator_explanation: '<p>Meets the criteria.</p>', review_result: '<p>Built in spring.</p>' }}
        end

        run_test! do |response|
          data = JSON.parse(response.body)['data']['budget_investment']

          expect(data['valuator_explanation']).to eq('<p>Meets the criteria.</p>')
          expect(data['review_result']).to eq('<p>Built in spring.</p>')
          expect(existing_investment.reload.review_result).to eq('<p>Built in spring.</p>')
        end
      end

      response '200', 'valuation finished in a separate request after the explanation was set' do
        let(:existing_investment) do
          create_investment_for_valuation(
            feasibility: 'unfeasible',
            valuator_explanation: '<p>Does not meet the criteria.</p>'
          )
        end
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              valuation_finished: true
            }
          }
        end

        run_test! do
          existing_investment.reload

          expect(existing_investment.valuation_finished).to be(true)
          expect(existing_investment.email_on_feasibility_sent_at).to be_present
        end
      end

      response '200', 'explanation updated without finishing the valuation' do
        let(:existing_investment) { create_investment_for_valuation }
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              valuator_explanation: '<p>Still under review.</p>'
            }
          }
        end

        run_test! do
          existing_investment.reload

          expect(existing_investment.valuator_explanation).to eq('<p>Still under review.</p>')
          expect(existing_investment.email_on_feasibility_sent_at).to be_nil
        end
      end

      response '422', 'unfeasible valuation finished without explanation' do
        let(:existing_investment) { create_investment_for_valuation }
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              feasibility: 'unfeasible',
              valuation_finished: true
            }
          }
        end

        run_test! do |response|
          data = JSON.parse(response.body)
          explanation_label = Budget::Investment.human_attribute_name(:valuator_explanation)

          expect(data['error']['messages']).to include(a_string_including(explanation_label))
          expect(existing_investment.reload.valuation_finished).to be(false)
        end
      end

      response '200', 'criteria check completed as feasible with changes' do
        let(:existing_investment) { create_investment_for_valuation }
        let(:id) { existing_investment.id }
        let(:explanation) { '<p>Built at the other end of the park.</p>' }
        let(:budget_investment) do
          {
            budget_investment: {
              feasibility: 'feasible_with_changes',
              valuator_explanation: explanation,
              valuation_finished: true
            }
          }
        end

        before do
          allow(Mailer).to receive(:budget_investment_feasible_with_changes).and_call_original
        end

        run_test! do |response|
          data = JSON.parse(response.body)
          existing_investment.reload

          expect(data['data']['budget_investment']['feasible']).to be(true)
          expect(data['data']['budget_investment']['feasible_with_changes']).to be(true)
          expect(existing_investment).to be_feasible_with_changes
          expect(existing_investment.email_on_feasibility_sent_at).to be_present
          expect(Mailer).to have_received(:budget_investment_feasible_with_changes).with(existing_investment)
        end
      end

      response '422', 'unknown feasibility value' do
        let(:existing_investment) { create_investment_for_valuation }
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              feasibility: 'maybe'
            }
          }
        end

        run_test! do |response|
          data = JSON.parse(response.body)
          feasibility_label = Budget::Investment.human_attribute_name(:feasibility)

          expect(data['error']['messages']).to include(a_string_including(feasibility_label))
          expect(existing_investment.reload.feasibility).to eq('undecided')
        end
      end

      response '422', 'feasible with changes valuation finished without explanation' do
        let(:existing_investment) { create_investment_for_valuation }
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              feasibility: 'feasible_with_changes',
              valuation_finished: true
            }
          }
        end

        run_test! do |response|
          data = JSON.parse(response.body)
          explanation_label = Budget::Investment.human_attribute_name(:valuator_explanation)

          expect(data['error']['messages']).to include(a_string_including(explanation_label))
          expect(existing_investment.reload.valuation_finished).to be(false)
        end
      end

      response '422', 'invalid request' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:existing_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Original Investment',
            description: 'Original Description'
          )
          investment.save!
          investment
        end
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              title: ''
            }
          }
        end

        before do
          allow_any_instance_of(Budget::Investment).to receive(:save).and_return(false)
          errors_mock = double('errors').as_null_object
          allow(errors_mock).to receive(:full_messages).and_return(['Title can\'t be blank'])
          allow_any_instance_of(Budget::Investment).to receive(:errors).and_return(errors_mock)
        end

        schema type: :object,
               properties: {
                 error: {
                   type: :object,
                   properties: {
                     messages: { type: :array, items: { type: :string } }
                   }
                 }
               }

        run_test!
      end

      response '403', 'forbidden - admin access required' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:existing_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Original Investment',
            description: 'Original Description'
          )
          investment.save!
          investment
        end
        let(:id) { existing_investment.id }
        before do
          api_client.update!(access_level: :public_data)
        end
        let(:budget_investment) do
          {
            budget_investment: {
              description: 'Updated description'
            }
          }
        end

        schema type: :object,
               properties: {
                 error: {
                   type: :object,
                   properties: {
                     type: { type: :string },
                     messages: { type: :array, items: { type: :string } }
                   }
                 }
               }

        run_test! do |response|
          data = JSON.parse(response.body)
          expect(data['error']['type']).to eq('forbidden')
        end
      end

      response '200', 'budget investment updated with base64 image' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:existing_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Original Investment',
            description: 'Original Description'
          )
          investment.save!
          investment
        end
        let(:id) { existing_investment.id }
        let(:budget_investment) do
          {
            budget_investment: {
              description: 'Updated description',
              image_attributes: {
                attachment: base64_fixture('clippy.png'),
                title: 'Updated Investment Image'
              }
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test! do |response|
          data = JSON.parse(response.body)
          expect(data['data']['budget_investment']).to be_present
          expect(response.status).to eq(200)
        end
      end

      unauthorized_response { let(:id) { 1 } }
    end

    delete 'Delete a budget investment' do
      tags 'Budget Investments'
      produces 'application/json'
      security [bearer_auth: []]
      description "Delete a budget investment and all associated voting data. This action is permanent and cannot be undone. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      response '200', 'budget investment deleted successfully' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:budget_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Test Investment',
            description: 'Test Description'
          )
          investment.save!
          investment
        end
        let(:id) { budget_investment.id }

        schema type: :object,
               properties: {
                 message: { type: :string }
               },
               required: ['message']

        run_test!
      end

      response '404', 'budget investment not found' do
        let(:id) { 999999 }
        run_test!
      end

      response '422', 'unable to delete budget investment' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:budget_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Test Investment',
            description: 'Test Description'
          )
          investment.save!
          investment
        end
        let(:id) { budget_investment.id }

        schema type: :object,
               properties: {
                 error: {
                   type: :object,
                   properties: {
                     messages: { type: :object }
                   }
                 }
               }

        before do
          allow_any_instance_of(Budget::Investment).to receive(:destroy).and_return(false)
          errors_mock = double('errors').as_null_object
          allow(errors_mock).to receive(:messages).and_return({ base: ['Cannot delete budget investment'] })
          allow_any_instance_of(Budget::Investment).to receive(:errors).and_return(errors_mock)
        end

        run_test!
      end

      response '403', 'forbidden - admin access required' do
        before do
          api_client.update!(access_level: :public_data)
        end

        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:budget_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Test Investment',
            description: 'Test Description'
          )
          investment.save!
          investment
        end
        let(:id) { budget_investment.id }

        schema type: :object,
               properties: {
                 error: {
                   type: :object,
                   properties: {
                     type: { type: :string },
                     messages: { type: :array, items: { type: :string } }
                   }
                 }
               }

        run_test! do |response|
          data = JSON.parse(response.body)
          expect(data['error']['type']).to eq('forbidden')
        end
      end

      unauthorized_response { let(:id) { 1 } }
    end
  end

  path '/api/budget_investments/{id}' do
    parameter name: :id, in: :path, type: :integer, description: 'Budget Investment ID'

    get 'Retrieve a budget investment (alias)' do
      tags 'Budget Investments'
      produces 'application/json'
      security [bearer_auth: []]
      description "Alias of `GET /api/investments/{id}`. Retrieve a single budget investment by ID with full details. Returns project information, feasibility assessment, admin valuation status, voting statistics, and selected status.#{ApiAccessRequirements::GET_READ_ONLY}"

      response '200', 'budget investment found and returned' do
        let(:budget) { Budget.create!(name: 'Test Budget', currency_symbol: '€') }
        let(:group) { budget.create_group!(name: 'Test Group') }
        let(:heading) { group.create_heading!(name: 'Test Heading', price: 1000000, allow_custom_content: true) }
        let(:budget_investment) do
          investment = Budget::Investment.new(
            author: api_client.user,
            heading: heading,
            budget: budget,
            resource_terms: true,
            title: 'Test Investment',
            description: 'Test Description'
          )
          investment.save!
          investment
        end
        let(:id) { budget_investment.id }

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     budget_investment: { '$ref' => '#/components/schemas/BudgetInvestment' }
                   },
                   required: ['budget_investment']
                 }
               },
               required: ['data']

        run_test!
      end

      response '404', 'budget investment not found' do
        let(:id) { 999999 }
        run_test!
      end

      unauthorized_response { let(:id) { 1 } }
    end
  end
end
