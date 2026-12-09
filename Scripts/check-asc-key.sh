#!/usr/bin/env bash
#
# Asks App Store Connect whether the API key in the secrets works, and prints only
# the answer: a status code, Apple's own error codes, and whether the two bundle
# identifiers exist. It never prints the key, the key id, the issuer or a token.
#
# Needs: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8. Optional: BUNDLE_PREFIX.
#
set -euo pipefail

export PREFIX="${BUNDLE_PREFIX:-com.malekalhamwe56}"

exec ruby -ropenssl -rjson -rbase64 -rnet/http -ruri <<'RUBY'
def fail_with(text)
  puts text
  exit 1
end

%w[ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8].each do |name|
  fail_with("The secret #{name} is empty.") if ENV[name].to_s.strip.empty?
end

issuer = ENV['ASC_ISSUER_ID'].strip
puts "Issuer id looks like a UUID: #{issuer.match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)}"
puts "Key id has 10 characters: #{ENV['ASC_KEY_ID'].strip.length == 10}"

begin
  key = OpenSSL::PKey.read(ENV['ASC_KEY_P8'])
rescue StandardError => e
  fail_with("The .p8 secret could not be read as a private key (#{e.class}).")
end

b64 = ->(data) { Base64.urlsafe_encode64(data, padding: false) }
now = Time.now.to_i
header = { alg: 'ES256', kid: ENV['ASC_KEY_ID'].strip, typ: 'JWT' }
claims = { iss: issuer, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' }
input = "#{b64.call(header.to_json)}.#{b64.call(claims.to_json)}"
der = key.sign(OpenSSL::Digest::SHA256.new, input)
raw = OpenSSL::ASN1.decode(der).value.map { |n| n.value.to_s(2).rjust(32, "\0") }.join
token = "#{input}.#{b64.call(raw)}"

def ask(path, token)
  uri = URI("https://api.appstoreconnect.apple.com#{path}")
  request = Net::HTTP::Get.new(uri)
  request['Authorization'] = "Bearer #{token}"
  Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(request) }
end

prefix = ENV['PREFIX']
["#{prefix}.PlayStream", "#{prefix}.PlayStream.playstreamwidgetextension"].each do |identifier|
  response = ask("/v1/bundleIds?filter%5Bidentifier%5D=#{identifier}&limit=5", token)
  puts "HTTP #{response.code} for #{identifier}"
  body = JSON.parse(response.body) rescue {}
  if response.code.to_i == 200
    found = (body['data'] || []).select { |item| item.dig('attributes', 'identifier') == identifier }
    puts "  bundle ids found with exactly that name: #{found.length}"
  else
    (body['errors'] || []).each do |error|
      puts "  Apple says: #{error['code']} / #{error['title']} / #{error['detail']}"
    end
  end
end

response = ask('/v1/apps?limit=5', token)
puts "HTTP #{response.code} listing apps"
if response.code.to_i == 200
  names = (JSON.parse(response.body)['data'] || []).map { |app| app.dig('attributes', 'bundleId') }
  puts "  apps whose bundle id starts with #{prefix}: #{names.count { |n| n.to_s.start_with?(prefix) }}"
end
RUBY
