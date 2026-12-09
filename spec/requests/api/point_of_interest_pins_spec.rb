# frozen_string_literal: true

require 'swagger_helper'

RSpec.describe 'Projekt Point Of Interest Pins API', type: :request, openapi_spec: 'v1/swagger.yaml' do
  let!(:api_client) { create_api_client }
  let(:Authorization) { "Bearer #{api_client.access_token}" }

let(:existing_poi_phase) { create_projekt_phase('ProjektPhase::PointOfInterestPhase') }
let(:existing_poi_category) do
  existing_poi_phase.projekt_point_of_interest_categories.create!(
    name: 'Existing Category', color: '#FF0000', icon: 'map-pin'
  )
end
let(:existing_poi_pin) do
  existing_poi_phase.projekt_point_of_interest_pins.create!(
    author: api_client.user,
    projekt_point_of_interest_category: existing_poi_category,
    map_location_attributes: { latitude: 52.52, longitude: 13.405, zoom: 15 }
  )
end

  path '/api/projekt_phases/{projekt_phase_id}/point_of_interest_pins' do
    parameter name: :projekt_phase_id, in: :path, type: :integer, description: 'Projekt Phase ID (PointOfInterestPhase)'

    get 'List projekt point of interest pins for a projekt phase' do
      tags 'Point Of Interest Pins'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve all point of interest pins for a specific projekt phase. #{ApiAccessRequirements::GET_READ_ONLY}"
      parameter name: :page, in: :query, type: :integer, description: 'Pagination page number (**default:** 1)', required: false
      parameter name: :per_page, in: :query, type: :integer, description: 'Number of items per page (**default:** 500, max: 2000)', required: false

      response '200', 'projekt point of interest pins found' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category) { poi_phase.projekt_point_of_interest_categories.create!(name: 'Test Category', color: '#FF0000', icon: 'icon-name') }
        let(:projekt_phase_id) { poi_phase.id }

        before do
          2.times do |i|
            pin = poi_phase.projekt_point_of_interest_pins.new(
              author: api_client.user,
              projekt_point_of_interest_category: category,
              map_location_attributes: {
                latitude: 52.5200 + i,
                longitude: 13.4050 + i,
                zoom: 15
              }
            )
            pin.save!
          end
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     pins: {
                       type: :array,
                       items: { '$ref' => '#/components/schemas/PointOfInterestPin' }
                     }
                   },
                   required: ['pins']
                 },
                 pagination: Schemas::Miscellaneous::PAGINATION_RESPONSE_SCHEMA
               },
               required: ['data']

        run_test!
      end

      response '403', 'phase hidden from read-only clients' do
        let(:projekt_phase_id) { existing_poi_phase.id }

        before do
          api_client.update!(access_level: :public_data)
          existing_poi_phase.update_column(:frontend_visibility, false)
        end

        run_test!
      end

      unauthorized_response { let(:projekt_phase_id) { 1 } }
    end

    post 'Create a projekt point of interest pin' do
      tags 'Point Of Interest Pins'
      consumes 'application/json'
      produces 'application/json'
      security [bearer_auth: []]
      description "Create a new point of interest pin on the map. Pins mark specific locations with descriptions, shapes and categories. Send external_source and external_id to sync pins from another system without duplicates; a second pin with the same pair in the phase is rejected. The pin is attributed to the content author of the API client; the author cannot be set or changed via the API. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      parameter name: :projekt_point_of_interest_pin, in: :body, description: 'Projekt point of interest pin creation payload', schema: { '$ref' => '#/components/schemas/PointOfInterestPinWriteParams' }

      response '201', 'projekt point of interest pin created' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category) { poi_phase.projekt_point_of_interest_categories.create!(name: 'Test Category', color: '#FF0000', icon: 'icon-name') }
        let(:projekt_phase_id) { poi_phase.id }
        let(:polygon) { [[[13.40, 52.52], [13.41, 52.52], [13.41, 52.53], [13.40, 52.52]]] }
        let(:projekt_point_of_interest_pin) do
          {
            projekt_point_of_interest_pin: {
              projekt_point_of_interest_category_id: category.id,
              external_source: 'stadtportal',
              external_id: 'A-1042',
              address: 'Engelplatz 2, 07743 Jena',
              created_by_staff: false,
              translations: {
                de: { title: 'Ernst-Abbe-Bücherei', description: 'Stadtbibliothek' },
                en: { title: 'Ernst Abbe library', description: 'City library' }
              },
              image_attributes: {
                title: 'Lesesaal',
                attachment: "data:image/jpeg;base64,#{Base64.strict_encode64(file_fixture('clippy.jpg').binread)}"
              },
              map_location_attributes: {
                latitude: 52.5200,
                longitude: 13.4050,
                zoom: 15,
                pin_color: '#004a83',
                features: {
                  type: 'FeatureCollection',
                  features: [{ type: 'Feature', geometry: { type: 'Polygon', coordinates: polygon }, properties: {} }]
                }
              }
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     pin: { '$ref' => '#/components/schemas/PointOfInterestPin' }
                   },
                   required: ['pin']
                 }
               },
               required: ['data']

        run_test! do |response|
          pin_data = JSON.parse(response.body)['data']['pin']

          expect(pin_data['external_source']).to eq('stadtportal')
          expect(pin_data['external_id']).to eq('A-1042')
          expect(pin_data['translations']['en']['description']).to eq('City library')
          expect(pin_data['translations']['en']['title']).to eq('Ernst Abbe library')
          expect(pin_data['address']).to eq('Engelplatz 2, 07743 Jena')
          expect(pin_data['created_by_staff']).to be(true)
          expect(pin_data['image']).to be_present
          expect(ProjektPointOfInterestPin.find(pin_data['id']).image.attachment).to be_attached
          expect(pin_data['map_location']['pin_color']).to eq('#004a83')
          expect(pin_data['map_location']['features']['features'].first['geometry']['coordinates']).to eq(polygon)
        end
      end

      response '422', 'invalid request' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:projekt_phase_id) { poi_phase.id }
        let(:projekt_point_of_interest_pin) do
          {
            projekt_point_of_interest_pin: {
              external_id: 'A-1',
              map_location_attributes: {
                latitude: 52.52,
                longitude: 13.405,
                zoom: 15
              }
            }
          }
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

      unauthorized_response { let(:projekt_phase_id) { 1 } }
      forbidden_response { let(:projekt_phase_id) { existing_poi_phase.id } }
    end
  end

  path '/api/point_of_interest_pins' do
    get 'List all projekt point of interest pins' do
      tags 'Point Of Interest Pins'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve a paginated list of all point of interest pins across all projekt phases. #{ApiAccessRequirements::GET_READ_ONLY}"
      parameter name: :page, in: :query, type: :integer, description: 'Pagination page number (**default:** 1)', required: false
      parameter name: :per_page, in: :query, type: :integer, description: 'Number of items per page (**default:** 500, max: 2000)', required: false

      response '200', 'projekt point of interest pins found' do
        let(:projekt1) { Projekt.create!(name: 'Projekt 1') }
        let(:projekt2) { Projekt.create!(name: 'Projekt 2') }
        let(:poi_phase1) { projekt1.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:poi_phase2) { projekt2.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category1) { poi_phase1.projekt_point_of_interest_categories.create!(name: 'Category 1', color: '#FF0000', icon: 'icon-1') }
        let(:category2) { poi_phase2.projekt_point_of_interest_categories.create!(name: 'Category 2', color: '#00FF00', icon: 'icon-2') }

        before do
          pin = poi_phase1.projekt_point_of_interest_pins.new(
            author: api_client.user,
            projekt_point_of_interest_category: category1,
            map_location_attributes: {
              latitude: 52.5200,
              longitude: 13.4050,
              zoom: 15
            }
          )
          pin.save!

          pin = poi_phase2.projekt_point_of_interest_pins.new(
            author: api_client.user,
            projekt_point_of_interest_category: category2,
            map_location_attributes: {
              latitude: 51.5074,
              longitude: -0.1278,
              zoom: 15
            }
          )
          pin.save!
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     pins: {
                       type: :array,
                       items: { '$ref' => '#/components/schemas/PointOfInterestPin' }
                     }
                   },
                   required: ['pins']
                 },
                 pagination: Schemas::Miscellaneous::PAGINATION_RESPONSE_SCHEMA
               },
               required: ['data']

        run_test!
      end

      unauthorized_response
    end
  end

  path '/api/point_of_interest_pins/{id}' do
    parameter name: :id, in: :path, type: :integer, description: 'Projekt Point Of Interest Pin ID'

    get 'Retrieve a projekt point of interest pin' do
      tags 'Point Of Interest Pins'
      produces 'application/json'
      security [bearer_auth: []]
      description "Retrieve a single point of interest pin by ID. #{ApiAccessRequirements::GET_READ_ONLY}"

      response '200', 'projekt point of interest pin found' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category) { poi_phase.projekt_point_of_interest_categories.create!(name: 'Test Category', color: '#FF0000', icon: 'icon-name') }
        let(:pin) do
          pin = poi_phase.projekt_point_of_interest_pins.new(
            author: api_client.user,
            projekt_point_of_interest_category: category,
            map_location_attributes: {
              latitude: 52.5200,
              longitude: 13.4050,
              zoom: 15
            }
          )
          pin.save!
          pin
        end
        let(:id) { pin.id }

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     pin: { '$ref' => '#/components/schemas/PointOfInterestPin' }
                   },
                   required: ['pin']
                 }
               },
               required: ['data']

        run_test!
      end

      response '404', 'projekt point of interest pin not found' do
        let(:id) { 999999 }

        run_test!
      end

      unauthorized_response { let(:id) { 1 } }
    end

    patch 'Update a projekt point of interest pin' do
      tags 'Point Of Interest Pins'
      consumes 'application/json'
      produces 'application/json'
      security [bearer_auth: []]
      description "Update an existing point of interest pin. Allows modifying pin location, description, and category. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      parameter name: :projekt_point_of_interest_pin, in: :body, description: 'Attributes to update on the projekt point of interest pin', schema: { '$ref' => '#/components/schemas/PointOfInterestPinWriteParams' }

      response '200', 'projekt point of interest pin updated' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category) { poi_phase.projekt_point_of_interest_categories.create!(name: 'Test Category', color: '#FF0000', icon: 'icon-name') }
        let(:test_pin) do
          pin = poi_phase.projekt_point_of_interest_pins.new(
            author: api_client.user,
            projekt_point_of_interest_category: category,
            map_location_attributes: {
              latitude: 52.5200,
              longitude: 13.4050,
              zoom: 15
            }
          )
          pin.save!
          pin
        end
        let(:id) { test_pin.id }
        let(:projekt_point_of_interest_pin) do
          {
            projekt_point_of_interest_pin: {
              title: 'Rats-Apotheke',
              address: 'Markt 2, 07743 Jena',
              created_by_staff: true,
              map_location_attributes: {
                latitude: 51.5074,
                longitude: -0.1278,
                zoom: 16
              }
            }
          }
        end

        schema type: :object,
               properties: {
                 data: {
                   type: :object,
                   properties: {
                     pin: { '$ref' => '#/components/schemas/PointOfInterestPin' }
                   },
                   required: ['pin']
                 }
               },
               required: ['data']

        run_test! do |response|
          pin_data = JSON.parse(response.body)['data']['pin']

          expect(pin_data['title']).to eq('Rats-Apotheke')
          expect(pin_data['address']).to eq('Markt 2, 07743 Jena')
          expect(pin_data['created_by_staff']).to be(false)
        end
      end

      response '404', 'projekt point of interest pin not found' do
        let(:id) { 999999 }
        let(:projekt_point_of_interest_pin) do
          {
            projekt_point_of_interest_pin: {
              }
          }
        end

        run_test!
      end

      response '422', 'invalid request' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category) { poi_phase.projekt_point_of_interest_categories.create!(name: 'Test Category', color: '#FF0000', icon: 'icon-name') }
        let(:test_pin) do
          pin = poi_phase.projekt_point_of_interest_pins.new(
            author: api_client.user,
            projekt_point_of_interest_category: category,
            map_location_attributes: {
              latitude: 52.5200,
              longitude: 13.4050,
              zoom: 15
            }
          )
          pin.save!
          pin
        end
        let(:id) { test_pin.id }
        let(:projekt_point_of_interest_pin) do
          {
            projekt_point_of_interest_pin: {
              map_location_attributes: {
                latitude: 'not a number'
              }
            }
          }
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

      unauthorized_response { let(:id) { 1 } }
      forbidden_response { let(:id) { existing_poi_pin.id } }
    end

    delete 'Delete a projekt point of interest pin' do
      tags 'Point Of Interest Pins'
      produces 'application/json'
      security [bearer_auth: []]
      description "Delete a point of interest pin. This action is permanent and cannot be undone. #{ApiAccessRequirements::ADMIN_REQUIRED}"

      response '200', 'projekt point of interest pin deleted' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category) { poi_phase.projekt_point_of_interest_categories.create!(name: 'Test Category', color: '#FF0000', icon: 'icon-name') }
        let(:pin) do
          pin = poi_phase.projekt_point_of_interest_pins.new(
            author: api_client.user,
            projekt_point_of_interest_category: category,
            map_location_attributes: {
              latitude: 52.5200,
              longitude: 13.4050,
              zoom: 15
            }
          )
          pin.save!
          pin
        end
        let(:id) { pin.id }

        schema type: :object,
               properties: {
                 message: { type: :string }
               },
               required: ['message']

        run_test!
      end

      response '404', 'projekt point of interest pin not found' do
        let(:id) { 999999 }

        run_test!
      end

      response '422', 'unable to delete projekt point of interest pin' do
        let(:projekt) { Projekt.create!(name: 'Projekt') }
        let(:poi_phase) { projekt.projekt_phases.create!(type: 'ProjektPhase::PointOfInterestPhase', active: true) }
        let(:category) { poi_phase.projekt_point_of_interest_categories.create!(name: 'Test Category', color: '#FF0000', icon: 'icon-name') }
        let(:pin) do
          pin = poi_phase.projekt_point_of_interest_pins.new(
            author: api_client.user,
            projekt_point_of_interest_category: category,
            map_location_attributes: {
              latitude: 52.5200,
              longitude: 13.4050,
              zoom: 15
            }
          )
          pin.save!
          pin
        end
        let(:id) { pin.id }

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
          allow_any_instance_of(ProjektPointOfInterestPin).to receive(:destroy).and_return(false)
          errors_mock = double('errors').as_null_object
          allow(errors_mock).to receive(:messages).and_return({ base: ['Cannot delete pin'] })
          allow_any_instance_of(ProjektPointOfInterestPin).to receive(:errors).and_return(errors_mock)
        end

        run_test!
      end

      unauthorized_response { let(:id) { 1 } }
      forbidden_response { let(:id) { existing_poi_pin.id } }
    end
  end
end
