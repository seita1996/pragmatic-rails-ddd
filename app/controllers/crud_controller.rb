# Ordinary catalog CRUD: no repository, Result, or use-case layers.
class CrudController < ApplicationController
  def index
    render json: model.order(:id)
  end

  def show
    render json: record
  end

  def create
    render json: model.create!(attributes), status: :created
  end

  def update
    item = record
    item.update!(attributes)
    render json: item
  end

  def destroy
    item = record
    if item.destroy
      head :no_content
    else
      render json: { errors: item.errors.to_hash }, status: :conflict
    end
  end

  private

  def record
    model.find(params[:id])
  end
end
