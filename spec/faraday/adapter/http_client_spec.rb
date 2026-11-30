# frozen_string_literal: true

RSpec.describe Faraday::Adapter::HTTPClient do
  # ruby gem defaults for testing purposes
  let(:httpclient_open) { 60 }
  let(:httpclient_read) { 60 }
  let(:httpclient_write) { 120 }

  features :request_body_on_query_methods, :reason_phrase_parse, :compression,
           :trace_method, :local_socket_binding

  it_behaves_like 'an adapter'

  it 'allows to provide adapter specific configs' do
    adapter = described_class.new do |client|
      client.keep_alive_timeout = 20
      client.ssl_config.timeout = 25
    end

    client = adapter.build_connection(url: URI.parse('https://example.com'))
    expect(client.keep_alive_timeout).to eq(20)
    expect(client.ssl_config.timeout).to eq(25)
  end

  context 'SSL Configuration' do
    let(:adapter) { described_class.new }
    let(:ssl_options) { Faraday::SSLOptions.new }
    let(:env) { { url: URI.parse('https://example.com'), ssl: ssl_options } }

    it 'reuses the default cert store across connections' do
      first = adapter.build_connection(env).ssl_config.cert_store
      second = adapter.build_connection(env).ssl_config.cert_store
      expect(second).to equal(first)
    end

    it 'does not reset connections when building again with the same options' do
      client = adapter.build_connection(env)
      expect(client).not_to receive(:reset_all)
      adapter.build_connection(env)
    end

    it 'keeps the HTTPClient default ciphers when none are given' do
      client = adapter.build_connection(env)
      expect(client.ssl_config.ciphers).to eq(HTTPClient::SSLConfig::CIPHERS_DEFAULT)
    end

    it 'skips SSL configuration when URL scheme is not https' do
      ssl_options.verify = false
      env[:url] = URI.parse('http://example.com')
      client = adapter.build_connection(env)
      expect(client.ssl_config.verify_mode).not_to eq(OpenSSL::SSL::VERIFY_NONE)
    end

    if Faraday::SSLOptions.members.include?(:ciphers)
      it 'sets the given ciphers' do
        ciphers = ['ECDHE-RSA-AES256-GCM-SHA384']
        ssl_options.ciphers = ciphers
        client = adapter.build_connection(env)
        expect(client.ssl_config.ciphers).to eq(ciphers)
      end
    end
  end

  context 'Options' do
    let(:request) { Faraday::RequestOptions.new }
    let(:env) { { request: request } }
    let(:options) { {} }
    let(:adapter) { Faraday::Adapter::HTTPClient.new }
    let(:client) { adapter.connection(url: URI.parse('https://example.com')) }

    it 'configures timeout' do
      assert_default_timeouts!

      request.timeout = 5
      adapter.configure_timeouts(client, request)

      expect(client.connect_timeout).to eq(5)
      expect(client.send_timeout).to eq(5)
      expect(client.receive_timeout).to eq(5)
    end

    it 'configures open timeout' do
      assert_default_timeouts!

      request.open_timeout = 1
      adapter.configure_timeouts(client, request)

      expect(client.connect_timeout).to eq(1)
      expect(client.send_timeout).to eq(httpclient_write)
      expect(client.receive_timeout).to eq(httpclient_read)
    end

    it 'configures multiple timeouts' do
      assert_default_timeouts!

      request.open_timeout = 1
      request.write_timeout = 10
      request.read_timeout = 5
      adapter.configure_timeouts(client, request)

      expect(client.connect_timeout).to eq(1)
      expect(client.send_timeout).to eq(10)
      expect(client.receive_timeout).to eq(5)
    end

    def assert_default_timeouts!
      expect(client.connect_timeout).to eq(httpclient_open)
      expect(client.send_timeout).to eq(httpclient_write)
      expect(client.receive_timeout).to eq(httpclient_read)
    end
  end
end
