FROM mcr.microsoft.com/dotnet/sdk:10.0.405-alpine3.24 AS build
WORKDIR /src
COPY InventoryService.csproj ./
RUN dotnet restore
COPY Program.cs ./
RUN dotnet publish -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0.16-alpine3.24
WORKDIR /app
COPY --from=build /out ./
USER 10001:10001
EXPOSE 8082
ENTRYPOINT ["dotnet", "InventoryService.dll"]
