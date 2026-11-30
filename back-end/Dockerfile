FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS base
WORKDIR /app
EXPOSE 8080

# A compilacao roda na arquitetura de quem constroi (o runner x64 do GitHub) e
# gera o binario para a arquitetura alvo (amd64 ou arm64, a VM A1.Flex e ARM).
# Emular o SDK do .NET em ARM pelo QEMU e lento e instavel; assim so o estagio
# final (copia de arquivos) roda emulado.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:8.0 AS build
ARG TARGETARCH
WORKDIR /src
COPY . .
RUN dotnet restore "ConnectVeiculos.API/ConnectVeiculos.API.csproj" -a $TARGETARCH
RUN dotnet publish "ConnectVeiculos.API/ConnectVeiculos.API.csproj" -c Release -a $TARGETARCH --self-contained false --no-restore -o /app/publish

FROM base AS final
WORKDIR /app
# Raiz ICP-Brasil v10: assina o certificado TLS das Sefaz (SP, SVRS) usadas pela
# NF-e. O Linux nao a traz; sem ela a conexao falha (unable to get local issuer).
# Conferida em 01/11/2026 contra a cadeia real de nfe.fazenda.sp.gov.br.
COPY certificados-icp/ICP-Brasilv10.crt /usr/local/share/ca-certificates/ICP-Brasilv10.crt
RUN update-ca-certificates
COPY --from=build /app/publish .
RUN mkdir -p /app/data /app/wwwroot/uploads
ENTRYPOINT ["dotnet", "ConnectVeiculos.API.dll"]
