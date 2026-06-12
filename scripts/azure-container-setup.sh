#!/usr/bin/env bash
set -euo pipefail

RESOURCE_GROUP="${RESOURCE_GROUP:-tym-llm-prod-rg}"
LOCATION="${LOCATION:-eastus}"
APP_SERVICE_PLAN="${APP_SERVICE_PLAN:-tym-llm-plan}"
WEBAPP_NAME="${WEBAPP_NAME:-}"
ACR_NAME="${ACR_NAME:-}"
GITHUB_REPO="${GITHUB_REPO:-inextricabil94/tym-llm-dotnet}"
GITHUB_BRANCH="${GITHUB_BRANCH:-main}"
OIDC_APP_NAME="${OIDC_APP_NAME:-github-tym-llm-dotnet}"

if [ -z "${WEBAPP_NAME}" ]; then
  echo "WEBAPP_NAME is required, for example: WEBAPP_NAME=tym-llm-prod ./scripts/azure-container-setup.sh" >&2
  exit 1
fi

if [ -z "${ACR_NAME}" ]; then
  echo "ACR_NAME is required and must be globally unique, for example: ACR_NAME=tymllmprod123 ./scripts/azure-container-setup.sh" >&2
  exit 1
fi

az account show >/dev/null

SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"

az group create \
  --name "${RESOURCE_GROUP}" \
  --location "${LOCATION}" \
  --query properties.provisioningState \
  -o tsv

az acr create \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${ACR_NAME}" \
  --sku Basic \
  --admin-enabled false \
  --query loginServer \
  -o tsv

az appservice plan create \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${APP_SERVICE_PLAN}" \
  --is-linux \
  --sku B1 \
  --query name \
  -o tsv

az webapp create \
  --resource-group "${RESOURCE_GROUP}" \
  --plan "${APP_SERVICE_PLAN}" \
  --name "${WEBAPP_NAME}" \
  --deployment-container-image-name mcr.microsoft.com/appsvc/staticsite:latest \
  --query defaultHostName \
  -o tsv

WEBAPP_PRINCIPAL_ID="$(az webapp identity assign \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${WEBAPP_NAME}" \
  --query principalId \
  -o tsv)"

ACR_ID="$(az acr show \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${ACR_NAME}" \
  --query id \
  -o tsv)"

az role assignment create \
  --assignee-object-id "${WEBAPP_PRINCIPAL_ID}" \
  --assignee-principal-type ServicePrincipal \
  --scope "${ACR_ID}" \
  --role AcrPull \
  >/dev/null

az webapp config set \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${WEBAPP_NAME}" \
  --generic-configurations '{"acrUseManagedIdentityCreds": true}' \
  >/dev/null

az webapp config appsettings set \
  --resource-group "${RESOURCE_GROUP}" \
  --name "${WEBAPP_NAME}" \
  --settings \
    WEBSITES_PORT=8080 \
    WEBSITES_ENABLE_APP_SERVICE_STORAGE=true \
    Tym__MediaRoot=/home/tym-media \
    "ConnectionStrings__TymDb=Data Source=/home/tym.db" \
  >/dev/null

CLIENT_ID="$(az ad app create --display-name "${OIDC_APP_NAME}" --query appId -o tsv)"
APP_OBJECT_ID="$(az ad app show --id "${CLIENT_ID}" --query id -o tsv)"

SP_OBJECT_ID="$(az ad sp create --id "${CLIENT_ID}" --query id -o tsv)"

RG_ID="$(az group show --name "${RESOURCE_GROUP}" --query id -o tsv)"
az role assignment create \
  --assignee-object-id "${SP_OBJECT_ID}" \
  --assignee-principal-type ServicePrincipal \
  --scope "${RG_ID}" \
  --role Contributor \
  >/dev/null

CREDENTIAL_FILE="$(mktemp)"
cat > "${CREDENTIAL_FILE}" <<JSON
{
  "name": "github-${GITHUB_BRANCH}",
  "issuer": "https://token.actions.githubusercontent.com",
  "subject": "repo:${GITHUB_REPO}:ref:refs/heads/${GITHUB_BRANCH}",
  "audiences": [
    "api://AzureADTokenExchange"
  ]
}
JSON

az ad app federated-credential create \
  --id "${APP_OBJECT_ID}" \
  --parameters "${CREDENTIAL_FILE}" \
  >/dev/null

rm -f "${CREDENTIAL_FILE}"

cat <<EOF

Azure resources are ready.

Frontend:
https://${WEBAPP_NAME}.azurewebsites.net/

Backend health:
https://${WEBAPP_NAME}.azurewebsites.net/health

Add these GitHub Actions secrets:
AZURE_CLIENT_ID=${CLIENT_ID}
AZURE_TENANT_ID=${TENANT_ID}
AZURE_SUBSCRIPTION_ID=${SUBSCRIPTION_ID}
OPENAI_API_KEY=<your OpenAI API key>

Add these GitHub Actions variables:
AZURE_RESOURCE_GROUP=${RESOURCE_GROUP}
AZURE_WEBAPP_NAME=${WEBAPP_NAME}
AZURE_CONTAINER_REGISTRY=${ACR_NAME}
OPENAI_MODEL=gpt-4o-mini
OPENAI_VISION_MODEL=gpt-4.1-mini

After the secrets and variables are set, run the "Azure Container Deploy" workflow.
EOF
