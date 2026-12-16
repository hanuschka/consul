class Geocoding::AddressesController < ApplicationController
  skip_authorization_check

  def index
    addresses = Geocoding::AddressLookup.search(params[:query].to_s.first(100))

    render json: addresses.map { |address|
      { label: address.label, lat: address.latitude.to_f, lng: address.longitude.to_f }
    }
  end
end
