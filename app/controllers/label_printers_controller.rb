#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

# Administration » Label printers: the label and receipt printers (one print agent each), their agents' tokens
# and status, and what they printed lately
class LabelPrintersController < ApplicationController
  layout 'admin'
  self.main_menu = false
  menu_item :label_printers

  before_action :require_admin
  before_action :find_printer, only: [:edit, :update, :destroy, :regenerate_token, :new_roll]
  accept_api_auth :paper

  def index
    @printers = LabelPrinter.sorted.to_a
    LabelJob.expire_lapsed
    @jobs = LabelJob.recent.without_image.includes(:label_printer, :user).limit(50)
  end

  # Paper: each printer's roll, how fast it's used and its months (Administration » Label printers » Paper)
  def paper
    @printers = LabelPrinter.sorted.to_a
    respond_to do |format|
      format.html
      format.json { render json: { printers: @printers.map(&:paper_usage), generated_at: Time.current } }
    end
  end

  # A roll changed that the agent couldn't see (its printer doesn't report status, or it was swapped early)
  def new_roll
    @printer.new_roll!(user: User.current)
    flash[:notice] = ERB::Util.h(l(:notice_qbo_labels_new_roll, name: @printer.name))
    redirect_to paper_label_printers_path
  end

  def new
    @printer = LabelPrinter.new
  end

  def create
    @printer = LabelPrinter.new(printer_params)
    @printer.generate_token
    if @printer.save
      render_token
    else
      render action: 'new'
    end
  end

  def edit; end

  def update
    if @printer.update(printer_params)
      flash[:notice] = l(:notice_successful_update)
      redirect_to label_printers_path
    else
      render action: 'edit'
    end
  end

  # A new token for the printer's agent; the old one stops working right away
  def regenerate_token
    @printer.generate_token
    @printer.save!
    render_token
  end

  def destroy
    @printer.destroy
    flash[:notice] = l(:notice_successful_delete)
    redirect_to label_printers_path
  end

  private

  def find_printer
    @printer = LabelPrinter.find(params[:id])
  rescue ActiveRecord::RecordNotFound
    render_404
  end

  def printer_params
    params.require(:label_printer).permit(:name, :kind, :active, :picked_printer_id)
  end

  # The token is only ever shown here, right after it's made
  def render_token
    response.headers['Cache-Control'] = 'no-store'
    render action: 'token'
  end
end
