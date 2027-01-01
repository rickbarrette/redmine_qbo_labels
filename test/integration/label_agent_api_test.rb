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

class LabelAgentApiTest < Redmine::IntegrationTest
  include QboLabelsTestHelper
  fixtures :users

  def setup
    @printer, @token = create_printer
  end

  def headers(token = @token)
    { 'Authorization' => "Bearer #{token}", 'CONTENT_TYPE' => 'application/json' }
  end

  def say(**agent)
    post '/label_agent/poll', params: { agent: { version: '2027.01.0' }.merge(agent) }.to_json,
         headers: { 'Authorization' => "Bearer #{@token}", 'CONTENT_TYPE' => 'application/json' }
    assert_response :success
    @printer.reload
    response.parsed_body
  end

  def test_labels_wait_until_a_printer_is_picked
    job = create_job(@printer)
    found = [{ id: 'brw1', name: 'QL-820NWB', host: '192.0.2.5' }, { id: 'brw2', name: 'QL-820NWB', host: '192.0.2.6' }, 'junk', { id: '' }]
    answer = say(printer_fixed: false, printer: nil, printers: found)
    assert @printer.needs_pick?
    assert_equal({ 'job' => nil, 'printer' => nil }, answer.slice('job', 'printer'))
    assert_equal %w[brw1 brw2], @printer.found_printers.pluck('id')

    @printer.update!(picked_printer_id: 'brw2')
    answer = say(printer_fixed: false, printer: nil, printers: found)
    assert_equal ['brw2', job.id], [answer['printer'], answer.dig('job', 'id')]
  end

  def test_labels_wait_while_the_agent_starts
    create_job(@printer)
    assert_nil say(printer_fixed: false, printer: nil, printers: [], searching: true)['job']
    assert say(printer_fixed: false, printer: 'a', printers: [{ id: 'a', name: 'QL', host: '192.0.2.5' }])['job']
  end

  def test_remembers_the_printer_for_a_restarted_agent
    say(printer_fixed: false, printer: 'brw1', printers: [{ id: 'brw1', name: 'QL', host: '192.0.2.5' }])
    assert_not @printer.needs_pick?
    assert_equal 'brw1', say(printer_fixed: false, printer: nil, printers: [])['printer']
    assert_not @printer.needs_pick?, 'none there: nothing to pick from'
    say(printer_fixed: false, printer: nil, printers: [{ id: 'new', name: 'QL', host: '192.0.2.9' }])
    assert @printer.needs_pick?, 'another printer took its place'
    assert_nil say(printer_fixed: true, printer: nil, printers: [])['printer']
  end

  def test_an_older_agent_has_nothing_to_pick
    create_job(@printer)
    answer = say(version: '2026.12.2')
    assert @printer.printer_fixed?
    assert answer['job']
    assert_nil answer['printer']
  end

  def test_unknown_token_is_refused
    post '/label_agent/poll', params: '{}', headers: headers('qbl_wrong')
    assert_response :unauthorized
    post '/label_agent/poll', params: '{}'
    assert_response :unauthorized
  end

  def test_poll_without_labels
    post '/label_agent/poll', params: '{}', headers: headers
    assert_response :success
    json = response.parsed_body
    assert_nil json['job']
    assert_equal 2, json['poll_seconds']
    assert @printer.reload.online?
  end

  def test_poll_hands_out_the_next_label
    job = create_job(@printer, copies: 2)
    post '/label_agent/poll', params: '{}', headers: headers
    assert_response :success
    json = response.parsed_body['job']
    assert_equal job.id, json['id']
    assert_equal %w[SMITH E1234], json['lines']
    assert_equal 2, json['copies']
    assert_equal 'printing', job.reload.status

    post '/label_agent/poll', params: '{}', headers: headers
    assert_nil response.parsed_body['job']
  end

  def test_poll_hands_out_a_picture
    receipt, token = create_printer(name: 'Front desk', kind: 'receipt')
    job = LabelJob.queue_image(printer: receipt, png: png, title: 'Ticket')
    post '/label_agent/poll', params: '{}', headers: headers(token)
    json = response.parsed_body['job']
    assert_equal job.id, json['id']
    assert_equal png, Base64.strict_decode64(json['image'])
    assert_nil json['lines']
  end

  def test_poll_records_what_the_agent_says
    post '/label_agent/poll', headers: headers,
         params: { agent: { version: '2026.11.0', printer_model: 'QL-820NWB', printer_address: '192.168.0.100:9100',
                            printer_status: 'Ready, 62mm continuous', other: 'x' } }.to_json
    assert_response :success
    @printer.reload
    assert_equal '2026.11.0', @printer.agent_version
    assert_equal 'QL-820NWB', @printer.printer_model
    assert_equal 'Ready, 62mm continuous', @printer.printer_status
  end

  def test_result_marks_the_label_printed_or_failed
    job = create_job(@printer)
    LabelJob.claim_next(@printer)
    post "/label_agent/jobs/#{job.id}/result", params: { status: 'printed' }.to_json, headers: headers
    assert_response :success
    assert_equal 'printed', job.reload.status

    # A repeated report changes nothing
    post "/label_agent/jobs/#{job.id}/result", params: { status: 'failed', error: 'x' }.to_json, headers: headers
    assert_response :success
    assert_equal 'printed', job.reload.status

    job = create_job(@printer)
    post "/label_agent/jobs/#{job.id}/result", params: { status: 'failed', error: 'Error: No media' }.to_json,
                                               headers: headers
    assert_equal 'failed', job.reload.status
    assert_equal 'Error: No media', job.error
  end

  def test_agents_report_the_paper_each_job_used_and_the_roll
    post '/label_agent/poll', params: { agent: { version: '2026.12.1', paper: 'ok' } }.to_json, headers: headers
    assert_equal 'ok', @printer.reload.paper_state

    job = create_job(@printer, status: 'printing')
    post "/label_agent/jobs/#{job.id}/result", params: { status: 'printed', paper_mm: 64, pieces: 1 }.to_json, headers: headers
    assert_response :success
    assert_equal [64, 1], job.reload.slice(:paper_mm, :pieces).values
    assert_equal 64, @printer.reload.roll_paper_mm
    # A repeated report doesn't count twice
    post "/label_agent/jobs/#{job.id}/result", params: { status: 'printed', paper_mm: 64, pieces: 1 }.to_json, headers: headers
    assert_equal 64, @printer.reload.roll_paper_mm

    post '/label_agent/poll', params: { agent: { paper: 'out' } }.to_json, headers: headers
    post '/label_agent/poll', params: { agent: { paper: 'ok' } }.to_json, headers: headers
    assert_equal %w[out loaded], @printer.paper_events.order(:id).pluck(:kind)
    assert_equal [0, 1], @printer.reload.slice(:roll_paper_mm, :rolls_used).values
  end

  def test_an_agent_only_reports_on_its_own_printers_labels
    other, = create_printer(name: 'Shop')
    job = create_job(other)
    post "/label_agent/jobs/#{job.id}/result", params: { status: 'printed' }.to_json, headers: headers
    assert_response :not_found
    assert_equal 'queued', job.reload.status
  end

  def test_polls_stay_out_of_the_log_unless_turned_on
    io = StringIO.new
    logger = ActiveSupport::Logger.new(io)
    previous = Rails.logger
    Rails.logger = ActiveSupport::BroadcastLogger.new(logger)
    begin
      post '/label_agent/poll', params: '{}', headers: headers
      assert_not_includes io.string, '/label_agent/poll'

      with_label_settings('log_requests' => '1') do
        post '/label_agent/poll', params: '{}', headers: headers
      end
      assert_includes io.string, 'Parts room agent'
    ensure
      Rails.logger = previous
    end
  end
end
