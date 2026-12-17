class CategoriesController < CrudController
  private

  def model = Category
  def attributes = params.require(:category).permit(:name)
end
