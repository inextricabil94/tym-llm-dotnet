FROM node:24-bookworm-slim AS ui-build
WORKDIR /src/src/Tym.Ui
COPY src/Tym.Ui/package*.json ./
RUN npm ci
COPY src/Tym.Ui/ ./
RUN npm run build

FROM mcr.microsoft.com/dotnet/sdk:8.0 AS api-build
WORKDIR /src
COPY src/Tym.Api/Tym.Api.csproj src/Tym.Api/
RUN dotnet restore src/Tym.Api/Tym.Api.csproj
COPY . .
RUN dotnet publish src/Tym.Api/Tym.Api.csproj -c Release -o /app/publish
COPY --from=ui-build /src/src/Tym.Ui/dist /app/publish/wwwroot

FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS runtime
RUN apt-get update \
    && apt-get install -y --no-install-recommends ffmpeg \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=api-build /app/publish .
ENV ASPNETCORE_URLS=http://+:8080
EXPOSE 8080
ENTRYPOINT ["dotnet", "Tym.Api.dll"]
