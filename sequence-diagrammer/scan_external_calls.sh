#!/usr/bin/env bash
# scan_external_calls.sh
#
# Surface candidate external interactions in a codebase so the sequence-diagrammer
# skill knows where to look. This is reconnaissance, not the diagram itself.
#
# Usage:
#   bash scan_external_calls.sh <path-to-source-root>
#
# Output is grouped by category. Each hit is "<file>:<line>: <code>".
# Read each relevant hit before drafting the diagram.

set -euo pipefail

ROOT="${1:-.}"

if [ ! -d "$ROOT" ]; then
  echo "Error: directory not found: $ROOT" >&2
  exit 1
fi

# Prefer ripgrep if present (much faster + respects .gitignore), fall back to grep.
if command -v rg >/dev/null 2>&1; then
  SEARCH() {
    # $1 = label, rest = patterns
    local label="$1"; shift
    local pattern
    pattern="$(printf '%s|' "$@")"
    pattern="${pattern%|}"
    echo ""
    echo "=== $label ==="
    rg --no-heading --line-number --color=never -e "$pattern" "$ROOT" 2>/dev/null \
      | head -n 100 || true
  }
else
  SEARCH() {
    local label="$1"; shift
    echo ""
    echo "=== $label ==="
    for pat in "$@"; do
      grep -rEn --color=never \
        --exclude-dir=node_modules --exclude-dir=.git --exclude-dir=dist --exclude-dir=build \
        --exclude-dir=.next --exclude-dir=.venv --exclude-dir=venv --exclude-dir=__pycache__ \
        "$pat" "$ROOT" 2>/dev/null | head -n 50 || true
    done
  }
fi

echo "Scanning: $ROOT"
echo "Categories below show candidate external interactions to investigate."
echo "Not every hit is meaningful — read the surrounding code before including in the diagram."

SEARCH "HTTP clients (outbound calls)" \
  "\bfetch\(" \
  "\baxios\.(get|post|put|patch|delete|request)\(" \
  "\bgot\.(get|post|put|patch|delete)\(" \
  "\brequests\.(get|post|put|patch|delete)\(" \
  "\bhttpx\.(get|post|put|patch|delete|AsyncClient)" \
  "\burllib\." \
  "\bnet/http\b" \
  "HttpClient" \
  "RestTemplate" \
  "WebClient"

SEARCH "Databases — SQL / ORM" \
  "\bprisma\.[a-zA-Z]+\.(findMany|findUnique|create|update|delete|upsert|count|aggregate)" \
  "\b(sequelize|knex|typeorm|drizzle)\." \
  "SELECT |INSERT INTO |UPDATE |DELETE FROM " \
  "\.query\(" \
  "\.execute\(" \
  "session\.(add|commit|query|execute)" \
  "@Repository\b|@Entity\b" \
  "EntityManager"

SEARCH "Databases — NoSQL / KV" \
  "\bmongoose\." \
  "\bMongoClient\b" \
  "\.collection\(" \
  "DynamoDB" \
  "Firestore" \
  "supabase\.(from|rpc|auth|storage)"

SEARCH "Caches" \
  "\bredis\." \
  "\bRedis\(" \
  "\bmemcached\b" \
  "\.cache\.(get|set|del)" \
  "@cache_"

SEARCH "Message queues / streaming / pub-sub" \
  "\bkafka\b" \
  "KafkaProducer|KafkaConsumer" \
  "\brabbitmq\b|amqplib|amqp\b" \
  "\bSQS\b|sqs\.send_message|sqs\.receive_message" \
  "\bSNS\b|sns\.publish" \
  "\bnats\b" \
  "\bpubsub\b|PublisherClient|SubscriberClient" \
  "bullmq|bee-queue|sidekiq|celery"

SEARCH "Auth / identity providers" \
  "passport\." \
  "next-auth|nextauth" \
  "oauth|OAuth" \
  "jwt\.(sign|verify|decode)" \
  "clerk|auth0|cognito|firebase\.auth|supabase\.auth"

SEARCH "Payments" \
  "stripe\." \
  "Stripe\(" \
  "paypal" \
  "braintree" \
  "checkout\.com|adyen|square" \
  "yookassa|tinkoff|cloudpayments|robokassa"

SEARCH "Email / SMS / push" \
  "sendgrid|mailgun|postmark|resend|ses\.send_email" \
  "twilio" \
  "nodemailer" \
  "firebase.*messaging|FCM|APNs"

SEARCH "AI / LLM SDKs" \
  "openai\.|OpenAI\(" \
  "anthropic\.|Anthropic\(" \
  "replicate\." \
  "@google/generative-ai|google\.generativeai" \
  "cohere"

SEARCH "File / object storage" \
  "\bs3\.|S3Client|getObject|putObject" \
  "gcs\.|Storage\(\)\.bucket" \
  "blob\.upload|BlobServiceClient" \
  "fs\.(readFile|writeFile|createReadStream|createWriteStream)" \
  "open\(.*['\"]w" \

SEARCH "HTTP route handlers (potential entry points)" \
  "\bapp\.(get|post|put|patch|delete)\(" \
  "\brouter\.(get|post|put|patch|delete)\(" \
  "\bfastify\.(get|post|put|patch|delete)\(" \
  "@(Get|Post|Put|Patch|Delete)\(" \
  "@app\.route\(|@router\." \
  "func\s+\w+\(.*ResponseWriter" \
  "export\s+(async\s+)?(GET|POST|PUT|PATCH|DELETE)\b" \
  "export\s+default\s+async\s+function\s+handler"

SEARCH "Background jobs / schedulers (potential entry points)" \
  "\bcron\.|node-cron|node-schedule" \
  "@Cron\(" \
  "@scheduled_task|@periodic_task" \
  "setInterval|setTimeout" \
  "celery\.task|@app\.task" \
  "Queue\(" \
  "Worker\("

SEARCH "Event listeners (potential entry points)" \
  "\.on\(['\"]" \
  "EventEmitter" \
  "addEventListener\(" \
  "@EventHandler|@Subscribe"

SEARCH "Inter-service calls (gRPC / internal RPC)" \
  "grpc\.|GrpcClient" \
  "@GrpcMethod|@GrpcService" \
  "trpc\.|createTRPCRouter" \
  "rabbit\.rpc|amqp\.rpc"

echo ""
echo "=== Done ==="
echo "Next: open the entry-point file from one of the 'Handlers' / 'Jobs' / 'Listeners' sections,"
echo "then trace forward through the external-call hits above."
