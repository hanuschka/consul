# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'Ideas API', type: :request, openapi_spec: 'v1/swagger.yaml' do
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
    category = Idea::Category.create!(name: 'Test Category') if defined?(Idea::Category)
    [user, category]
  end

  path '/api/ideas' do
    get 'List ideas' do
      tags 'Ideas'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve a paginated list of accepted citizen ideas. Ideas that are still pending, including ideas created through the API without `accepted: true`, are not listed until they are accepted. Filters and sorting apply to the whole list before it is paginated. #{ApiAccessRequirements::GET_READ_ONLY}"
      parameter name: :page, in: :query, type: :integer, required: false, description: 'Pagination page number (**default:** 1)'
      parameter name: :per_page, in: :query, type: :integer, required: false, description: 'Number of items per page (**default:** 500, max: 2000)'
      parameter name: :acceptance, in: :query, type: :string, enum: %w[accepted pending all], required: false, description: 'Admin clients only: list accepted ideas (**default**), pending ideas, or all. Read-only clients always get accepted ideas.'

      response '200', 'pending ideas listed for an admin client' do
        let(:acceptance) { 'pending' }

        before do
          Idea.create!(author: api_client.user, resource_terms: true, title: 'Pending Idea', description: 'Waiting')
          Idea.create!(author: api_client.user, resource_terms: true, admin_accepted_at: Time.current, title: 'Accepted Idea', description: 'Listed')
        end

        run_test! do |response|
          titles = JSON.parse(response.body)['data']['ideas'].map { it['title'] }

          expect(titles).to eq(['Pending Idea'])
        end
      end

      response '200', 'ideas found and returned' do
        before do
          _user, _category = create_minimal_prereqs
          2.times do |i|
            idea = Idea.new(
              author: api_client.user,
              resource_terms: true,
              admin_accepted_at: Time.current,
              title: "Idea #{i}",
              description: "Description for idea #{i}"
            )
            idea.save!
          end
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     ideas: { type: :array, items: { '$ref' => '#/components/schemas/Idea' } }
                   },
                   required: ['ideas']
                 },
                 pagination: { type: :object }
               },
               required: ['data']

        run_test!
      end

      response '200', 'ideas found with public_data access' do
        before do
          api_client.update!(access_level: :public_data)
          _user, _category = create_minimal_prereqs
          2.times do |i|
            idea = Idea.new(
              author: api_client.user,
              resource_terms: true,
              admin_accepted_at: Time.current,
              title: "Idea #{i}",
              description: "Description for idea #{i}"
            )
            idea.save!
          end
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     ideas: { type: :array, items: { '$ref' => '#/components/schemas/Idea' } }
                   },
                   required: ['ideas']
                 },
                 pagination: { type: :object }
               },
               required: ['data']

        run_test!
      end

      unauthorized_response
    end

    post 'Create an idea' do
      tags 'Ideas'
      consumes 'application/json'
      produces 'application/json'
      security [bearer_auth: []]
      description "Submit a new citizen idea for community improvement. A new idea is pending and not listed until it is accepted, either here with `accepted: true` or later through the update endpoint. Supports categorization, video attachments, location mapping, image attachments, and optional on-behalf-of attribution. Requires acceptance of terms and conditions. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      parameter name: :idea, in: :body, description: 'Idea submission with required title/description and optional category, location, video, image, and behalf-of information', schema: {
        type: :object,
        properties: {
          idea: {
            type: :object,
            properties: {
              title: { type: :string },
              description: { type: :string },
              video_url: { type: :string, nullable: true },
              on_behalf_of: { type: :string, nullable: true },
              idea_category_id: { type: :integer, nullable: true },
              resource_terms: { type: :boolean },
              accepted: { type: :boolean, nullable: true, description: 'Set to true to accept the idea, which publishes it in the ideas list and starts its timeframe. Ideas created without it stay pending and are not listed.' },
              official_answer: { type: :string, nullable: true, description: 'Official answer of the administration in the current language (HTML), shown on the public idea page. Creating an idea with an answer emails nobody.' },
              timeframe: { type: :integer, description: 'Days the idea collects supports after acceptance' },
              votes_needed_for_success: { type: :integer, description: 'Supports the idea needs to succeed' },
              translations: Schemas::Miscellaneous.translations_schema(%w[title description official_answer]),
              map_location_attributes: { '$ref' => '#/components/schemas/MapLocationWriteParams' },
              image_attributes: {
                type: :object,
                nullable: true,
                description: 'Optional: Image to illustrate the idea (photo, diagram, visualization, etc.). Upload as base64-encoded data. Recommended for presenting visual evidence or demonstrating the idea concept.',
                properties: {
                  id: { type: :integer, nullable: true },
                  title: { type: :string, nullable: true, description: 'Image caption, alt text, or brief description. Used for accessibility and displayed with the image. Helps visually-impaired users understand the image content.' },
                  attachment: { type: :string, nullable: true, description: 'Base64-encoded image file. Required when adding a new image. Supported formats: JPEG, PNG, GIF, WebP (recommended max 5MB for optimal performance).' },
                  cached_attachment: { type: :string, nullable: true },
                  credits: { type: :string, nullable: true, description: 'Image source attribution, photographer/artist name, or copyright information. Displayed with the image to give proper credit.' },
                  ai_generated: { type: :boolean, nullable: true, description: 'Set to true when the image was created or edited with AI; the public page then shows the AI disclosure label' },
                  user_id: { type: :integer, nullable: true },
                  _destroy: { type: :boolean, nullable: true, description: 'Set to true to remove the current image from the idea. Does not affect other idea properties.' }
                }
              },
              documents_attributes: {
                type: :array,
                nullable: true,
                description: 'Array of document attachments (PDFs, Word docs, spreadsheets, etc.) to support the idea. New documents are attributed to the content author of the API client; the author cannot be set or changed via the API. Upload each file as base64, bare or as a data URI (data:application/pdf;base64,...); invalid base64 returns 422. Returned documents carry a download url.',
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
              }
            },
            required: %w[title description resource_terms]
          }
        },
        required: ['idea']
      }

      response '201', 'idea created' do
        let(:idea) do
          {
            idea: {
              title: 'New Idea',
              description: 'A meaningful description',
              resource_terms: true
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     idea: { '$ref' => '#/components/schemas/Idea' }
                   },
                   required: ['idea']
                 }
               },
               required: ['data']

        run_test!
      end

      response '422', 'invalid request' do
        let(:idea) do
          {
            idea: {
              title: '',
              description: ''
            }
          }
        end

        before do
          allow_any_instance_of(Idea).to receive(:save).and_return(false)
          errors_mock = double('errors').as_null_object
          allow(errors_mock).to receive(:full_messages).and_return(['Title can\'t be blank'])
          allow_any_instance_of(Idea).to receive(:errors).and_return(errors_mock)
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

      response '201', 'idea created with base64 image' do
        let(:idea) do
          {
            idea: {
              title: 'New Idea',
              description: 'A meaningful description',
              resource_terms: true,
              image_attributes: {
                attachment: base64_fixture('clippy.jpg'),
                title: 'Idea Cover Image'
              }
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     idea: { '$ref' => '#/components/schemas/Idea' }
                   },
                   required: ['idea']
                 }
               },
               required: ['data']

        run_test! do |response|
          data = JSON.parse(response.body)
          expect(data['data']['idea']).to be_present
          expect(response.status).to eq(201)
        end
      end

      forbidden_response

      unauthorized_response
    end
  end

  path '/api/ideas/{id}' do
    parameter name: :id, in: :path, type: :integer, description: 'Idea ID'

    get 'Retrieve an idea' do
      tags 'Ideas'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve a single idea by ID with all its details. #{ApiAccessRequirements::GET_READ_ONLY}"

      response '200', 'idea found' do
        let(:idea) do
          idea = Idea.new(
            author: api_client.user,
            resource_terms: true,
            admin_accepted_at: Time.current,
            title: 'Test Idea',
            description: 'Test Description'
          )
          idea.save!
          idea
        end
        let(:id) { idea.id }

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     idea: { '$ref' => '#/components/schemas/Idea' }
                   },
                   required: ['idea']
                 }
               },
               required: ['data']

        run_test!
      end

      response '200', 'idea found with public_data access, with the official answer' do
        before { api_client.update!(access_level: :public_data) }

        let(:idea) do
          Idea.create!(
            author: api_client.user,
            resource_terms: true,
            admin_accepted_at: Time.current,
            title: 'Test Idea',
            description: 'Test Description',
            official_answer: '<p>We will build it.</p>'
          )
        end
        let(:id) { idea.id }

        run_test! do |response|
          idea_data = JSON.parse(response.body)['data']['idea']

          expect(idea_data['official_answer']).to eq('<p>We will build it.</p>')
          expect(idea_data['translations']['en']['official_answer']).to eq('<p>We will build it.</p>')
        end
      end

      response '403', 'pending idea with public_data access' do
        before { api_client.update!(access_level: :public_data) }

        let(:idea) do
          Idea.create!(author: api_client.user, resource_terms: true, title: 'Pending Idea', description: 'Waiting')
        end
        let(:id) { idea.id }

        run_test!
      end

      response '404', 'idea not found' do
        let(:id) { 999999 }
        run_test!
      end

      unauthorized_response { let(:id) { 1 } }
    end

    patch 'Update an idea' do
      tags 'Ideas'
      consumes 'application/json'
      produces 'application/json'
      security [bearer_auth: []]
      description "Update an existing idea with new content, category, location, video, or image, or accept it with `accepted: true`. Can add, replace, or remove the idea image. All fields are optional - only provide fields to change. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      parameter name: :idea, in: :body, description: 'Idea attributes to update (title, description, category, video_url, image, translations). Any field not provided remains unchanged.', schema: {
        type: :object,
        properties: {
          idea: {
            type: :object,
            properties: {
              title: { type: :string, nullable: true },
              description: { type: :string, nullable: true },
              video_url: { type: :string, nullable: true },
              on_behalf_of: { type: :string, nullable: true },
              idea_category_id: { type: :integer, nullable: true },
              accepted: { type: :boolean, nullable: true, description: 'true accepts the idea, so it appears in the ideas list and its timeframe starts; accepting an already accepted idea keeps the original acceptance date. false moves it back to pending, which removes it from the list.' },
              official_answer: { type: :string, nullable: true, description: 'Official answer of the administration in the current language (HTML), shown on the public idea page. The first answer an idea gets, in any language, emails its author while the setting ideas.email_on_official_answer is on; later changes email nobody.' },
              timeframe: { type: :integer, description: 'Days the idea collects supports after acceptance' },
              votes_needed_for_success: { type: :integer, description: 'Supports the idea needs to succeed' },
              translations: Schemas::Miscellaneous.translations_schema(%w[title description official_answer]),
              map_location_attributes: { '$ref' => '#/components/schemas/MapLocationWriteParams' },
              image_attributes: {
                type: :object,
                nullable: true,
                description: 'Update, replace, or remove the idea image. Attach a new image (base64-encoded), update metadata (title/credits), or set _destroy=true to remove. All fields are optional.',
                properties: {
                  id: { type: :integer, nullable: true },
                  title: { type: :string, nullable: true, description: 'Updated image caption or alt text. Improves accessibility by describing the image content for screen readers.' },
                  attachment: { type: :string, nullable: true, description: 'Base64-encoded image file to replace current image. Supported formats: JPEG, PNG, GIF, WebP (recommended max 5MB). Omit to keep existing image.' },
                  cached_attachment: { type: :string, nullable: true },
                  credits: { type: :string, nullable: true, description: 'Updated image source attribution, photographer/artist name, or copyright notice. Properly credits original creators.' },
                  ai_generated: { type: :boolean, nullable: true, description: 'Set to true when the image was created or edited with AI; the public page then shows the AI disclosure label' },
                  user_id: { type: :integer, nullable: true },
                  _destroy: { type: :boolean, nullable: true, description: 'Set to true to remove the image entirely from the idea while preserving the idea text and other properties.' }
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
              }
            }
          }
        }
      }

      response '200', 'idea updated' do
        let(:existing_idea) do
          idea = Idea.new(
            author: api_client.user,
            resource_terms: true,
            admin_accepted_at: Time.current,
            title: 'Original Idea',
            description: 'Original Description'
          )
          idea.save!
          idea
        end
        let(:id) { existing_idea.id }
        let(:idea) do
          {
            idea: {
              description: 'Updated description'
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     idea: { '$ref' => '#/components/schemas/Idea' }
                   },
                   required: ['idea']
                 }
               },
               required: ['data']

        run_test!
      end

      response '200', 'official answer, timeframe and texts per language written' do
        let(:existing_idea) do
          Idea.create!(
            author: api_client.user,
            resource_terms: true,
            admin_accepted_at: Time.current,
            title: 'Original Idea',
            description: 'Original Description'
          )
        end
        let(:id) { existing_idea.id }
        let(:idea) do
          {
            idea: {
              timeframe: 90,
              votes_needed_for_success: 250,
              translations: {
                en: { official_answer: '<p>We will build it.</p>' },
                de: { title: 'Mehr Bänke', description: 'Bänke im Stadtpark', official_answer: '<p>Wird umgesetzt.</p>' }
              }
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     idea: { '$ref' => '#/components/schemas/Idea' }
                   },
                   required: ['idea']
                 }
               },
               required: ['data']

        run_test! do |response|
          idea_data = JSON.parse(response.body)['data']['idea']

          expect(idea_data['timeframe']).to eq(90)
          expect(idea_data['votes_needed_for_success']).to eq(250)
          expect(idea_data['official_answer']).to eq('<p>We will build it.</p>')
          expect(idea_data['translations']['de']['official_answer']).to eq('<p>Wird umgesetzt.</p>')
        end
      end

      response '200', 'pending idea accepted' do
        let(:existing_idea) do
          Idea.create!(
            author: api_client.user,
            resource_terms: true,
            title: 'Pending Idea',
            description: 'Waiting for acceptance'
          )
        end
        let(:id) { existing_idea.id }
        let(:idea) { { idea: { accepted: true } } }

        run_test! do |response|
          status = JSON.parse(response.body)['data']['idea']['status']

          expect(status).to eq('active')
          expect(Idea.accepted).to include(existing_idea)
        end
      end

      response '403', 'forbidden - admin access required' do
        before do
          api_client.update!(access_level: :public_data)
        end

        let(:existing_idea) do
          idea = Idea.new(
            author: api_client.user,
            resource_terms: true,
            admin_accepted_at: Time.current,
            title: 'Original Idea',
            description: 'Original Description'
          )
          idea.save!
          idea
        end
        let(:id) { existing_idea.id }
        let(:idea) do
          {
            idea: {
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

      response '422', 'invalid request' do
        let(:existing_idea) do
          idea = Idea.new(
            author: api_client.user,
            resource_terms: true,
            admin_accepted_at: Time.current,
            title: 'Original Idea',
            description: 'Original Description'
          )
          idea.save!
          idea
        end
        let(:id) { existing_idea.id }
        let(:idea) do
          {
            idea: {
              title: ''
            }
          }
        end

        before do
          allow_any_instance_of(Idea).to receive(:save).and_return(false)
          errors_mock = double('errors').as_null_object
          allow(errors_mock).to receive(:full_messages).and_return(['Title can\'t be blank'])
          allow_any_instance_of(Idea).to receive(:errors).and_return(errors_mock)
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

      response '200', 'idea updated with base64 image' do
        let(:existing_idea) do
          idea = Idea.new(
            author: api_client.user,
            resource_terms: true,
            admin_accepted_at: Time.current,
            title: 'Original Idea',
            description: 'Original Description'
          )
          idea.save!
          idea
        end
        let(:id) { existing_idea.id }
        let(:idea) do
          {
            idea: {
              description: 'Updated description',
              image_attributes: {
                attachment: base64_fixture('clippy.jpg'),
                title: 'Updated Idea Image'
              }
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     idea: { '$ref' => '#/components/schemas/Idea' }
                   },
                   required: ['idea']
                 }
               },
               required: ['data']

        run_test! do |response|
          data = JSON.parse(response.body)
          expect(data['data']['idea']).to be_present
          expect(response.status).to eq(200)
        end
      end

      unauthorized_response { let(:id) { 1 } }
    end
  end
end

