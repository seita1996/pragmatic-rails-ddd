class LocationsController < CrudController
  private

  def model = Location
  def attributes = params.require(:location).permit(:name)
end
