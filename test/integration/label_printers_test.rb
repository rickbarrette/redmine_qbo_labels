#The MIT License (MIT)
#
#Copyright (c) 2026 rick barrette
#
#Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
#
#The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
#
#THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

require File.expand_path('../test_helper', __dir__)

class LabelPrintersTest < Redmine::IntegrationTest
  include QboLabelsTestHelper
  fixtures :users, :email_addresses

  def test_admins_add_a_printer_and_see_its_token_once
    log_user('admin', 'admin')
    get '/label_printers'
    assert_response :success

    assert_difference 'LabelPrinter.count', 1 do
      post '/label_printers', params: { label_printer: { name: 'Parts room', active: '1' } }
    end
    assert_response :success
    token = css_select('pre.qbo-label-token').first.text.strip
    assert LabelPrinter.authenticate(token)
    assert_includes response.body, 'AGENT_TOKEN'
    # The published image, not a build on the shop's computer
    assert_includes response.body, 'image: gitea.rickbarrette.org/wrenchinu-public/redmine-qbo-label-agent:latest'
    assert_not_includes response.body, 'build:'
    assert_equal 'no-store', response.headers['Cache-Control']

    get '/label_printers'
    assert_not_includes response.body, token
  end

  def test_a_receipt_printer_gets_the_star_compose_file
    log_user('admin', 'admin')
    post '/label_printers', params: { label_printer: { name: 'Front desk', kind: 'receipt', active: '1' } }
    assert_response :success
    assert LabelPrinter.find_by(name: 'Front desk').receipt?
    assert_includes response.body, 'PRINTER_TYPE: star'
    assert_includes response.body, 'image: gitea.rickbarrette.org/wrenchinu-public/redmine-qbo-label-agent:latest'
    assert_not_includes response.body, 'QL-820NWB'

    get '/label_printers'
    assert_includes response.body, 'Receipt printer'
  end

  def test_new_token
    printer, token = create_printer
    log_user('admin', 'admin')
    post "/label_printers/#{printer.id}/regenerate_token"
    assert_response :success
    assert_nil LabelPrinter.authenticate(token)
  end

  def test_admins_only
    log_user('jsmith', 'jsmith')
    get '/label_printers'
    assert_response :forbidden
  end

  def test_paper_page_shows_each_roll_and_counts_a_new_roll_by_hand
    LabelPaperEvent.delete_all
    LabelPrintDay.delete_all
    printer, = create_printer
    printer.paper_reported!('ok')
    2.times { create_job(printer, status: 'printing').finish!(printed: true, paper_mm: 7_620, pieces: 100) }
    log_user('admin', 'admin')

    get '/label_printers'
    assert_select 'td.paper a.paper-ok', text: 'Paper in'
    assert_select 'td.paper small', text: '50% of the roll used'

    get '/label_printers/paper'
    assert_response :success
    assert_select "#paper-#{printer.id} [data-roll-used='50']"
    assert_select "#paper-#{printer.id} [data-roll-length]", text: /30.5 m/
    assert_select "#paper-#{printer.id} table.label-paper-months tbody tr", 1

    post "/label_printers/#{printer.id}/new_roll"
    assert_redirected_to '/label_printers/paper'
    assert_equal [1, 0], printer.reload.slice(:rolls_used, :roll_paper_mm).values
    assert_equal 'replaced', printer.paper_events.last.kind
  end

  def test_paper_json_with_an_admins_api_key
    printer, = create_printer
    with_settings rest_api_enabled: '1' do
      get '/label_printers/paper.json', headers: { 'X-Redmine-API-Key' => User.find(1).api_key }
      assert_response :success
      json = response.parsed_body['printers'].first
      assert_equal [printer.name, 'label', 30_480], [json['name'], json['kind'], json['roll_length_mm']]

      get '/label_printers/paper.json', headers: { 'X-Redmine-API-Key' => User.find(2).api_key }
      assert_response :forbidden
    end
  end

  def test_only_admins_see_paper
    log_user('jsmith', 'jsmith')
    get '/label_printers/paper'
    assert_response :forbidden
  end
end
