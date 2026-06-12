# Azure Container Deployment

This deployment path serves the React UI and ASP.NET Core API from one Azure App Service container. It is the preferred Azure path for this project because the container installs FFmpeg for video ingestion.

## Required Tools

- Azure CLI
- Permission to create resource groups, App Service, Azure Container Registry, app registrations, and role assignments

## Create Azure Resources

Run from the repository root after `az login`:

```bash
WEBAPP_NAME=tym-llm-prod \
ACR_NAME=tymllmprod123 \
LOCATION=eastus \
./scripts/azure-container-setup.sh
```

`WEBAPP_NAME` becomes the public hostname:

```text
https://<WEBAPP_NAME>.azurewebsites.net/
https://<WEBAPP_NAME>.azurewebsites.net/health
```

`ACR_NAME` must be globally unique and can contain only letters and numbers.

## Configure GitHub Actions

Add the secrets printed by the setup script:

- `AZURE_CLIENT_ID`
- `AZURE_TENANT_ID`
- `AZURE_SUBSCRIPTION_ID`
- `OPENAI_API_KEY`

Add the variables printed by the setup script:

- `AZURE_RESOURCE_GROUP`
- `AZURE_WEBAPP_NAME`
- `AZURE_CONTAINER_REGISTRY`
- `OPENAI_MODEL`
- `OPENAI_VISION_MODEL`

Then run the `Azure Container Deploy` workflow from GitHub Actions.

## Runtime Notes

The workflow sets these App Service settings:

- `WEBSITES_PORT=8080`
- `WEBSITES_ENABLE_APP_SERVICE_STORAGE=true`
- `Tym__MediaRoot=/home/tym-media`
- `ConnectionStrings__TymDb=Data Source=/home/tym.db`

This keeps prototype SQLite state and uploaded media on App Service persistent storage. For production, move timeline data to Azure PostgreSQL or Azure SQL and media files to Azure Blob Storage.
