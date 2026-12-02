require_relative "../spec_helper"
require "sift"

describe Sift::Client do
  let(:base) { "https://api.siftscience.com/v205/events" }
  let(:props) { {:$user_id => "123", :$order_id => "o1"} }
  let(:headers) { {"content-type" => "application/json; charset=UTF-8"} }

  def track_with(query, opts, body = {:status => 0, :error_message => "OK"})
    stub = stub_request(:post, base + query)
           .to_return(:status => 200, :body => MultiJson.dump(body), :headers => headers)
    response = Sift::Client.new(:api_key => "foobar").track("$create_order", props, opts)
    expect(stub).to have_been_requested
    response
  end

  it "does not send return_signals when not set, nil or empty" do
    [{}, {:return_signals => nil}, {:return_signals => []}, {:return_signals => [nil, " ", ""]}].each do |extra|
      WebMock.reset!
      track_with("?return_score=true", {:return_score => true}.merge(extra))
    end
  end

  it "sends one alias" do
    track_with("?return_score=true&return_signals=country", :return_score => true, :return_signals => ["country"])
  end

  it "sends several aliases comma-joined and encoded" do
    stub_request(:post, base).with(query: hash_including("return_signals" => "country,ip_network"))
      .to_return(:status => 200, :body => "{}", :headers => headers)
    Sift::Client.new(:api_key => "foobar").track("$create_order", props,
      :return_score => true, :return_signals => ["country", "ip_network"])
    expect(WebMock).to have_requested(:post, base)
      .with(query: {"return_score" => "true", "return_signals" => "country,ip_network"})
  end

  it "cleans nil, blank, whitespace and duplicates, keeping order" do
    track_with("?return_score=true&return_signals=b,a,c", :return_score => true,
               :return_signals => ["b", nil, " a ", "", "b", "c", "a"])
  end

  it "sends 16 aliases unchanged" do
    aliases = (1..16).map { |i| "sig#{i}" }
    track_with("?return_score=true&return_signals=#{aliases.join(',')}", :return_score => true,
               :return_signals => aliases)
  end

  it "composes with other options" do
    stub_request(:post, base).with(query: hash_including({})).to_return(:status => 200, :body => "{}", :headers => headers)
    Sift::Client.new(:api_key => "foobar").track("$create_order", props,
      :return_score => true, :return_workflow_status => true, :return_route_info => true,
      :abuse_types => ["payment_abuse"], :include_score_percentiles => "true",
      :return_signals => ["country"])
    expect(WebMock).to have_requested(:post, base).with(query: {
      "return_score" => "true", "return_workflow_status" => "true", "return_route_info" => "true",
      "abuse_types" => "payment_abuse", "fields" => "SCORE_PERCENTILES", "return_signals" => "country"
    })
  end

  it "exposes signals (incl. null) and signal_errors, tolerating unknown error values" do
    body = '{"status":0,"error_message":"OK","score_response":{"status":0,"signals":' \
           '{"country":"US","ip_network":null,"account_age_days":"412.0"},"signal_errors":' \
           '{"bad":"INVALID_SIGNAL","new":"SOME_FUTURE_ERROR"}}}'
    stub_request(:post, base).with(query: hash_including({})).to_return(:status => 200, :body => body, :headers => headers)
    r = Sift::Client.new(:api_key => "foobar").track("$create_order", props,
      :return_score => true, :return_signals => ["country"])
    sr = r.body["score_response"]
    expect(sr["signals"]).to eq("country" => "US", "ip_network" => nil, "account_age_days" => "412.0")
    expect(sr["signals"]).to have_key("ip_network")
    expect(sr["signal_errors"]["new"]).to eq("SOME_FUTURE_ERROR")
  end

  it "handles responses without signals, and with only signal_errors" do
    stub_request(:post, base).with(query: hash_including({})).to_return(:status => 200,
      :body => '{"status":0,"score_response":{"status":0}}', :headers => headers)
    sr = Sift::Client.new(:api_key => "foobar").track("$create_order", props, :return_score => true).body["score_response"]
    expect(sr["signals"]).to be_nil
    expect(sr["signal_errors"]).to be_nil

    stub_request(:post, base).with(query: hash_including({})).to_return(:status => 200,
      :body => '{"status":0,"score_response":{"status":0,"signal_errors":{"x":"INVALID_SIGNAL"}}}', :headers => headers)
    sr = Sift::Client.new(:api_key => "foobar").track("$create_order", props, :return_score => true).body["score_response"]
    expect(sr["signals"]).to be_nil
    expect(sr["signal_errors"]).to eq("x" => "INVALID_SIGNAL")
  end
end
