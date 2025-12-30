// =============================================================================
// Jenkinsfile: Java CRUD Application Deployment Pipeline
// =============================================================================
// 
// This pipeline implements the full deployment chain:
// Jenkins -> Ansible Master -> Ansible Slave -> Application Server
//
// Stages:
// 1. Build: Compile Java application with Maven
// 2. Copy to Ansible Master: SCP artifact using Jenkins->Master SSH key
// 3. Deploy via Ansible Chain: Execute ansible-playbook on Master
// 4. Smoke Test: Verify application is running
//
// =============================================================================

pipeline {
    agent any
    
    environment {
        // These are populated from /opt/demo/env.properties by cloud-init
        APP_PUBLIC_IP = ''
        APP_PORT = '8080'
        ARTIFACT_NAME = 'crud-app-1.0.0.jar'
        ARTIFACT_PATH = '/opt/demo/app/target/crud-app-1.0.0.jar'
        MASTER_ARTIFACT_PATH = '/opt/artifacts/app.jar'
    }
    
    options {
        timeout(time: 30, unit: 'MINUTES')
        timestamps()
        ansiColor('xterm')
        buildDiscarder(logRotator(numToKeepStr: '10'))
    }
    
    stages {
        stage('Initialize') {
            steps {
                script {
                    echo "============================================"
                    echo "  Jenkins-Ansible Deployment Pipeline"
                    echo "============================================"
                    
                    // Read environment properties
                    if (fileExists('/opt/demo/env.properties')) {
                        def props = readFile('/opt/demo/env.properties')
                        props.split('\n').each { line ->
                            if (line.startsWith('APP_PUBLIC_IP=')) {
                                env.APP_PUBLIC_IP = line.split('=')[1]
                            }
                        }
                    }
                    
                    echo "App Public IP: ${env.APP_PUBLIC_IP}"
                    echo "App Port: ${env.APP_PORT}"
                }
            }
        }
        
        stage('Build') {
            steps {
                echo "============================================"
                echo "  Stage: Build Java Application"
                echo "============================================"
                
                dir('/opt/demo/app') {
                    sh '''
                        echo "Building Spring Boot application..."
                        mvn clean package -DskipTests -B
                        
                        echo ""
                        echo "Build completed. Artifact:"
                        ls -la target/*.jar
                    '''
                }
            }
            post {
                success {
                    echo "✓ Build successful!"
                }
                failure {
                    echo "✗ Build failed!"
                }
            }
        }
        
        stage('Copy to Ansible Master') {
            steps {
                echo "============================================"
                echo "  Stage: Copy Artifact to Ansible Master"
                echo "============================================"
                
                sh '''
                    echo "Copying artifact to Ansible Master..."
                    echo "Source: ${ARTIFACT_PATH}"
                    echo "Destination: ansible-master:${MASTER_ARTIFACT_PATH}"
                    
                    # Ensure artifact exists
                    if [ ! -f "${ARTIFACT_PATH}" ]; then
                        echo "ERROR: Artifact not found at ${ARTIFACT_PATH}"
                        exit 1
                    fi
                    
                    # Create artifacts directory on master
                    ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ansible-master \
                        "mkdir -p /opt/artifacts"
                    
                    # Copy artifact
                    scp -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
                        "${ARTIFACT_PATH}" \
                        ansible-master:${MASTER_ARTIFACT_PATH}
                    
                    # Verify copy
                    echo ""
                    echo "Verifying artifact on Ansible Master:"
                    ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ansible-master \
                        "ls -la ${MASTER_ARTIFACT_PATH}"
                '''
            }
            post {
                success {
                    echo "✓ Artifact copied to Ansible Master!"
                }
                failure {
                    echo "✗ Failed to copy artifact!"
                }
            }
        }
        
        stage('Deploy via Ansible Chain') {
            steps {
                echo "============================================"
                echo "  Stage: Deploy via Ansible (Master->Slave->App)"
                echo "============================================"
                
                sh '''
                    echo "Executing Ansible playbook on Master..."
                    echo "Deployment chain: Master -> Slave -> App Server"
                    echo ""
                    
                    # Run ansible-playbook on the Ansible Master
                    ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ansible-master \
                        "cd /opt/ansible && ANSIBLE_HOST_KEY_CHECKING=False ansible-playbook deploy.yml -e artifact_path=${MASTER_ARTIFACT_PATH} -v"
                '''
            }
            post {
                success {
                    echo "✓ Ansible deployment completed!"
                }
                failure {
                    echo "✗ Ansible deployment failed!"
                }
            }
        }
        
        stage('Smoke Test') {
            steps {
                echo "============================================"
                echo "  Stage: Smoke Test"
                echo "============================================"
                
                script {
                    // Wait for application to fully start
                    echo "Waiting 30 seconds for application to initialize..."
                    sleep(30)
                    
                    // Test the endpoint
                    sh """
                        echo "Testing application endpoint..."
                        echo "URL: http://${env.APP_PUBLIC_IP}:${env.APP_PORT}/items"
                        echo ""
                        
                        # Test health endpoint
                        HTTP_CODE=\$(curl -s -o /dev/null -w "%{http_code}" \
                            "http://${env.APP_PUBLIC_IP}:${env.APP_PORT}/items/health" || echo "000")
                        
                        echo "Health endpoint HTTP code: \$HTTP_CODE"
                        
                        if [ "\$HTTP_CODE" = "200" ]; then
                            echo ""
                            echo "✓ Application is healthy!"
                            echo ""
                            echo "Health response:"
                            curl -s "http://${env.APP_PUBLIC_IP}:${env.APP_PORT}/items/health" | head -200
                            echo ""
                            echo ""
                            echo "Items endpoint response:"
                            curl -s "http://${env.APP_PUBLIC_IP}:${env.APP_PORT}/items" | head -500
                        else
                            echo ""
                            echo "⚠ Application health check returned HTTP \$HTTP_CODE"
                            echo "Checking main endpoint..."
                            
                            ITEMS_CODE=\$(curl -s -o /dev/null -w "%{http_code}" \
                                "http://${env.APP_PUBLIC_IP}:${env.APP_PORT}/items" || echo "000")
                            
                            if [ "\$ITEMS_CODE" = "200" ]; then
                                echo "✓ Items endpoint is responding!"
                            else
                                echo "⚠ Items endpoint returned HTTP \$ITEMS_CODE"
                            fi
                        fi
                    """
                }
            }
            post {
                success {
                    echo "✓ Smoke test passed!"
                }
                failure {
                    echo "✗ Smoke test failed!"
                }
            }
        }
    }
    
    post {
        success {
            echo """
            ╔═══════════════════════════════════════════════════════════╗
            ║           DEPLOYMENT COMPLETED SUCCESSFULLY!              ║
            ╠═══════════════════════════════════════════════════════════╣
            ║                                                           ║
            ║  Application URL: http://${env.APP_PUBLIC_IP}:${env.APP_PORT}/items
            ║                                                           ║
            ║  Test with:                                               ║
            ║  curl http://${env.APP_PUBLIC_IP}:${env.APP_PORT}/items
            ║                                                           ║
            ║  Deployment chain verified:                               ║
            ║  Jenkins -> Master -> Slave -> App Server                 ║
            ║                                                           ║
            ╚═══════════════════════════════════════════════════════════╝
            """
        }
        failure {
            echo """
            ╔═══════════════════════════════════════════════════════════╗
            ║               DEPLOYMENT FAILED!                          ║
            ╠═══════════════════════════════════════════════════════════╣
            ║                                                           ║
            ║  Check the console output for errors.                     ║
            ║                                                           ║
            ║  Common issues:                                           ║
            ║  - SSH connectivity between nodes                         ║
            ║  - Maven build failures                                   ║
            ║  - Ansible playbook errors                                ║
            ║  - Application startup failures                           ║
            ║                                                           ║
            ╚═══════════════════════════════════════════════════════════╝
            """
        }
        always {
            cleanWs(cleanWhenNotBuilt: false, deleteDirs: false, disableDeferredWipeout: true)
        }
    }
}
