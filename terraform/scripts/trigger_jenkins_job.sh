#!/bin/bash
# =============================================================================
# Helper Script: Manually Trigger Jenkins Job
# =============================================================================

set -e

JENKINS_IP="${1:-$JENKINS_PUBLIC_IP}"
JENKINS_PORT="${2:-8080}"
JENKINS_USER="${3:-admin}"
JENKINS_PASS="${4:-$JENKINS_ADMIN_PASSWORD}"
JOB_NAME="${5:-java-crud-deploy}"

if [ -z "$JENKINS_IP" ] || [ -z "$JENKINS_PASS" ]; then
    echo "Usage: $0 <jenkins_ip> <port> <user> <password> [job_name]"
    echo ""
    echo "Or set environment variables:"
    echo "  JENKINS_PUBLIC_IP"
    echo "  JENKINS_ADMIN_PASSWORD"
    exit 1
fi

JENKINS_URL="http://$JENKINS_IP:$JENKINS_PORT"

echo "Jenkins URL: $JENKINS_URL"
echo "Job Name: $JOB_NAME"
echo ""

# Get CSRF crumb
echo "Getting CSRF crumb..."
CRUMB_RESPONSE=$(curl -s -u "$JENKINS_USER:$JENKINS_PASS" "$JENKINS_URL/crumbIssuer/api/json")

if echo "$CRUMB_RESPONSE" | grep -q "crumb"; then
    CRUMB=$(echo "$CRUMB_RESPONSE" | jq -r '.crumb')
    CRUMB_FIELD=$(echo "$CRUMB_RESPONSE" | jq -r '.crumbRequestField')
    echo "Got crumb: $CRUMB"
    
    # Trigger with crumb
    echo "Triggering job..."
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
        -u "$JENKINS_USER:$JENKINS_PASS" \
        -H "$CRUMB_FIELD: $CRUMB" \
        "$JENKINS_URL/job/$JOB_NAME/build")
else
    echo "CSRF disabled or error getting crumb, triggering without..."
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
        -u "$JENKINS_USER:$JENKINS_PASS" \
        "$JENKINS_URL/job/$JOB_NAME/build")
fi

echo "HTTP Response: $HTTP_CODE"

if [ "$HTTP_CODE" = "201" ] || [ "$HTTP_CODE" = "200" ] || [ "$HTTP_CODE" = "302" ]; then
    echo "SUCCESS: Job triggered!"
    echo ""
    echo "View build at: $JENKINS_URL/job/$JOB_NAME/"
else
    echo "FAILED: Could not trigger job (HTTP $HTTP_CODE)"
    exit 1
fi
