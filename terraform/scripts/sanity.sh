#!/bin/bash
# =============================================================================
# Sanity Check Script
# Runs at end of terraform apply to validate the entire deployment
# =============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration from environment (set by Terraform)
JENKINS_IP="${JENKINS_PUBLIC_IP}"
JENKINS_PORT="${JENKINS_PORT:-8080}"
APP_IP="${APP_PUBLIC_IP}"
APP_PORT="${APP_PORT:-8080}"
JENKINS_USER="${JENKINS_ADMIN_USER:-admin}"
JENKINS_PASS="${JENKINS_ADMIN_PASSWORD}"
SSH_KEY="${SSH_KEY_PATH}"
REPORT_FILE="${REPORT_PATH:-./sanity-report.txt}"
TIMEOUT_MINS="${TIMEOUT_MINUTES:-20}"

# Counters
PASSED=0
FAILED=0
WARNINGS=0

# Timestamp
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S %Z')

# Initialize report
init_report() {
    cat > "$REPORT_FILE" << EOF
================================================================================
                        SANITY REPORT
================================================================================
Generated: $TIMESTAMP
================================================================================

INFRASTRUCTURE DETAILS:
-----------------------
Jenkins Server:
  Public IP:  $JENKINS_IP
  Private IP: ${JENKINS_PRIVATE_IP}
  Port:       $JENKINS_PORT

Ansible Master:
  Public IP:  ${MASTER_PUBLIC_IP}
  Private IP: ${MASTER_PRIVATE_IP}

Ansible Slave:
  Public IP:  ${SLAVE_PUBLIC_IP}
  Private IP: ${SLAVE_PRIVATE_IP}

Application Server:
  Public IP:  $APP_IP
  Private IP: ${APP_PRIVATE_IP}
  Port:       $APP_PORT

================================================================================
                        TEST RESULTS
================================================================================

EOF
}

# Add result to report
log_result() {
    local test_name="$1"
    local status="$2"
    local details="$3"
    
    echo "[$status] $test_name" >> "$REPORT_FILE"
    if [ -n "$details" ]; then
        echo "    Details: $details" >> "$REPORT_FILE"
    fi
    echo "" >> "$REPORT_FILE"
    
    if [ "$status" = "PASS" ]; then
        ((PASSED++))
        echo -e "${GREEN}✓ PASS${NC}: $test_name"
    elif [ "$status" = "FAIL" ]; then
        ((FAILED++))
        echo -e "${RED}✗ FAIL${NC}: $test_name"
        if [ -n "$details" ]; then
            echo -e "  ${RED}$details${NC}"
        fi
    else
        ((WARNINGS++))
        echo -e "${YELLOW}⚠ WARN${NC}: $test_name"
        if [ -n "$details" ]; then
            echo -e "  ${YELLOW}$details${NC}"
        fi
    fi
}

# Print section header
section() {
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "" >> "$REPORT_FILE"
    echo "--- $1 ---" >> "$REPORT_FILE"
    echo "" >> "$REPORT_FILE"
}

# Wait for Jenkins to be ready
wait_for_jenkins() {
    section "Waiting for Jenkins to be Ready"
    
    local max_attempts=60
    local attempt=1
    
    echo "Waiting for Jenkins at http://$JENKINS_IP:$JENKINS_PORT..."
    
    while [ $attempt -le $max_attempts ]; do
        if curl -s -o /dev/null -w "%{http_code}" "http://$JENKINS_IP:$JENKINS_PORT/login" 2>/dev/null | grep -q "200\|403"; then
            log_result "Jenkins HTTP Reachable" "PASS" "Responded after $attempt attempts"
            return 0
        fi
        echo "  Attempt $attempt/$max_attempts - waiting..."
        sleep 10
        ((attempt++))
    done
    
    log_result "Jenkins HTTP Reachable" "FAIL" "Did not respond after $max_attempts attempts"
    return 1
}

# Test SSH chain
test_ssh_chain() {
    section "Testing SSH Chain"
    
    # Ensure SSH key has correct permissions
    chmod 600 "$SSH_KEY" 2>/dev/null || true
    
    # Common SSH options
    SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=30 -o BatchMode=yes"
    
    # Test 1: Local -> Jenkins
    echo "Testing: Local -> Jenkins..."
    if ssh $SSH_OPTS -i "$SSH_KEY" ubuntu@$JENKINS_IP "echo 'JENKINS_OK'" 2>/dev/null | grep -q "JENKINS_OK"; then
        log_result "SSH Local->Jenkins" "PASS"
    else
        log_result "SSH Local->Jenkins" "FAIL" "Could not SSH to Jenkins"
        return 1
    fi
    
    # Test 2: Jenkins -> Master
    echo "Testing: Jenkins -> Ansible Master..."
    if ssh $SSH_OPTS -i "$SSH_KEY" ubuntu@$JENKINS_IP "ssh ansible-master 'echo MASTER_OK'" 2>/dev/null | grep -q "MASTER_OK"; then
        log_result "SSH Jenkins->Master" "PASS"
    else
        log_result "SSH Jenkins->Master" "FAIL" "Could not SSH from Jenkins to Master"
        return 1
    fi
    
    # Test 3: Master -> Slave (through Jenkins)
    echo "Testing: Ansible Master -> Ansible Slave..."
    if ssh $SSH_OPTS -i "$SSH_KEY" ubuntu@$JENKINS_IP "ssh ansible-master 'ssh ansible-slave echo SLAVE_OK'" 2>/dev/null | grep -q "SLAVE_OK"; then
        log_result "SSH Master->Slave" "PASS"
    else
        log_result "SSH Master->Slave" "FAIL" "Could not SSH from Master to Slave"
        return 1
    fi
    
    # Test 4: Slave -> App (through Jenkins+Master)
    echo "Testing: Ansible Slave -> App Server..."
    if ssh $SSH_OPTS -i "$SSH_KEY" ubuntu@$JENKINS_IP "ssh ansible-master 'ssh ansible-slave \"ssh app-server echo APP_OK\"'" 2>/dev/null | grep -q "APP_OK"; then
        log_result "SSH Slave->App" "PASS"
    else
        log_result "SSH Slave->App" "FAIL" "Could not SSH from Slave to App"
        return 1
    fi
    
    return 0
}

# Trigger Jenkins job
trigger_jenkins_job() {
    section "Triggering Jenkins Pipeline"
    
    local job_name="java-crud-deploy"
    local jenkins_url="http://$JENKINS_IP:$JENKINS_PORT"
    
    # Get CSRF crumb
    echo "Getting Jenkins CSRF crumb..."
    local crumb_response
    crumb_response=$(curl -s -u "$JENKINS_USER:$JENKINS_PASS" "$jenkins_url/crumbIssuer/api/json" 2>/dev/null)
    
    if [ -z "$crumb_response" ] || echo "$crumb_response" | grep -q "error"; then
        # Try without crumb (CSRF might be disabled)
        echo "CSRF protection might be disabled, proceeding without crumb..."
        local crumb=""
        local crumb_field=""
    else
        local crumb=$(echo "$crumb_response" | jq -r '.crumb' 2>/dev/null)
        local crumb_field=$(echo "$crumb_response" | jq -r '.crumbRequestField' 2>/dev/null)
    fi
    
    # Trigger the build
    echo "Triggering job: $job_name..."
    local trigger_response
    local http_code
    
    if [ -n "$crumb" ] && [ "$crumb" != "null" ]; then
        http_code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
            -u "$JENKINS_USER:$JENKINS_PASS" \
            -H "$crumb_field: $crumb" \
            "$jenkins_url/job/$job_name/build" 2>/dev/null)
    else
        http_code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
            -u "$JENKINS_USER:$JENKINS_PASS" \
            "$jenkins_url/job/$job_name/build" 2>/dev/null)
    fi
    
    if [ "$http_code" = "201" ] || [ "$http_code" = "200" ] || [ "$http_code" = "302" ]; then
        log_result "Jenkins Job Triggered" "PASS" "HTTP $http_code"
    else
        log_result "Jenkins Job Triggered" "WARN" "HTTP $http_code - Job might not exist yet or trigger failed"
        # Try to check if job exists
        local job_check
        job_check=$(curl -s -u "$JENKINS_USER:$JENKINS_PASS" "$jenkins_url/job/$job_name/api/json" 2>/dev/null)
        if echo "$job_check" | grep -q "\"name\":\"$job_name\""; then
            echo "Job exists, retrying trigger..."
            sleep 10
            if [ -n "$crumb" ] && [ "$crumb" != "null" ]; then
                http_code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
                    -u "$JENKINS_USER:$JENKINS_PASS" \
                    -H "$crumb_field: $crumb" \
                    "$jenkins_url/job/$job_name/build" 2>/dev/null)
            else
                http_code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
                    -u "$JENKINS_USER:$JENKINS_PASS" \
                    "$jenkins_url/job/$job_name/build" 2>/dev/null)
            fi
            if [ "$http_code" = "201" ] || [ "$http_code" = "200" ] || [ "$http_code" = "302" ]; then
                log_result "Jenkins Job Triggered (retry)" "PASS" "HTTP $http_code"
            fi
        else
            echo "Job not found, it might still be initializing..."
        fi
        return 1
    fi
    
    return 0
}

# Wait for Jenkins job to complete
wait_for_job() {
    section "Waiting for Jenkins Job to Complete"
    
    local job_name="java-crud-deploy"
    local jenkins_url="http://$JENKINS_IP:$JENKINS_PORT"
    local timeout=$((TIMEOUT_MINS * 60))
    local elapsed=0
    local interval=15
    
    echo "Waiting for build to complete (timeout: ${TIMEOUT_MINS} minutes)..."
    
    # Wait a bit for build to start
    sleep 20
    
    while [ $elapsed -lt $timeout ]; do
        # Get last build info
        local build_info
        build_info=$(curl -s -u "$JENKINS_USER:$JENKINS_PASS" \
            "$jenkins_url/job/$job_name/lastBuild/api/json" 2>/dev/null)
        
        if [ -n "$build_info" ] && ! echo "$build_info" | grep -q "error"; then
            local building=$(echo "$build_info" | jq -r '.building' 2>/dev/null)
            local result=$(echo "$build_info" | jq -r '.result' 2>/dev/null)
            local build_num=$(echo "$build_info" | jq -r '.number' 2>/dev/null)
            
            if [ "$building" = "false" ]; then
                if [ "$result" = "SUCCESS" ]; then
                    log_result "Jenkins Job Completed" "PASS" "Build #$build_num - SUCCESS"
                    return 0
                elif [ "$result" = "FAILURE" ]; then
                    log_result "Jenkins Job Completed" "FAIL" "Build #$build_num - FAILURE"
                    return 1
                elif [ "$result" = "ABORTED" ]; then
                    log_result "Jenkins Job Completed" "FAIL" "Build #$build_num - ABORTED"
                    return 1
                fi
            else
                echo "  Build #$build_num still running... (${elapsed}s elapsed)"
            fi
        else
            echo "  No build info yet... (${elapsed}s elapsed)"
        fi
        
        sleep $interval
        elapsed=$((elapsed + interval))
    done
    
    log_result "Jenkins Job Completed" "FAIL" "Timeout after ${TIMEOUT_MINS} minutes"
    return 1
}

# Test application endpoint
test_app_endpoint() {
    section "Testing Application Endpoint"
    
    local app_url="http://$APP_IP:$APP_PORT/items"
    local max_attempts=10
    local attempt=1
    
    echo "Testing: $app_url"
    
    while [ $attempt -le $max_attempts ]; do
        local http_code
        http_code=$(curl -s -o /dev/null -w "%{http_code}" "$app_url" 2>/dev/null)
        
        if [ "$http_code" = "200" ]; then
            log_result "App Endpoint Reachable" "PASS" "HTTP $http_code"
            
            # Try to get actual response
            local response
            response=$(curl -s "$app_url" 2>/dev/null | head -c 500)
            echo "  Response: $response"
            echo "    Response sample: ${response:0:200}" >> "$REPORT_FILE"
            
            return 0
        fi
        
        echo "  Attempt $attempt/$max_attempts - HTTP $http_code, waiting..."
        sleep 10
        ((attempt++))
    done
    
    log_result "App Endpoint Reachable" "FAIL" "HTTP $http_code after $max_attempts attempts"
    return 1
}

# Generate summary
generate_summary() {
    local total=$((PASSED + FAILED + WARNINGS))
    
    cat >> "$REPORT_FILE" << EOF

================================================================================
                        SUMMARY
================================================================================
Total Tests: $total
Passed:      $PASSED
Failed:      $FAILED
Warnings:    $WARNINGS

Overall Status: $([ $FAILED -eq 0 ] && echo "SUCCESS" || echo "FAILED")
================================================================================

ACCESS INFORMATION:
-------------------
Jenkins URL:    http://$JENKINS_IP:$JENKINS_PORT
Jenkins User:   $JENKINS_USER
Jenkins Pass:   (see terraform output jenkins_admin_password)

App URL:        http://$APP_IP:$APP_PORT/items

SSH to Jenkins: ssh -i $SSH_KEY ubuntu@$JENKINS_IP

SSH Chain Test:
  ssh -i $SSH_KEY ubuntu@$JENKINS_IP "ssh ansible-master 'ssh ansible-slave \"ssh app-server hostname\"'"

================================================================================
EOF

    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}                              SUMMARY${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "Total Tests: $total"
    echo -e "${GREEN}Passed:      $PASSED${NC}"
    echo -e "${RED}Failed:      $FAILED${NC}"
    echo -e "${YELLOW}Warnings:    $WARNINGS${NC}"
    echo ""
    
    if [ $FAILED -eq 0 ]; then
        echo -e "${GREEN}╔═══════════════════════════════════════════════════════════╗${NC}"
        echo -e "${GREEN}║                    ALL TESTS PASSED!                      ║${NC}"
        echo -e "${GREEN}╚═══════════════════════════════════════════════════════════╝${NC}"
    else
        echo -e "${RED}╔═══════════════════════════════════════════════════════════╗${NC}"
        echo -e "${RED}║                 SOME TESTS FAILED                         ║${NC}"
        echo -e "${RED}╚═══════════════════════════════════════════════════════════╝${NC}"
    fi
    
    echo ""
    echo -e "Report saved to: ${BLUE}$REPORT_FILE${NC}"
    echo ""
}

# Main execution
main() {
    echo ""
    echo -e "${BLUE}╔═══════════════════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BLUE}║            TERRAFORM DEPLOYMENT SANITY CHECK                              ║${NC}"
    echo -e "${BLUE}╚═══════════════════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    
    # Initialize report
    init_report
    
    # Run tests
    wait_for_jenkins || true
    test_ssh_chain || true
    trigger_jenkins_job || true
    wait_for_job || true
    test_app_endpoint || true
    
    # Generate summary
    generate_summary
    
    # Exit with appropriate code
    if [ $FAILED -gt 0 ]; then
        exit 1
    fi
    exit 0
}

# Run main
main "$@"
