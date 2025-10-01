FROM golang:1.22 AS build
WORKDIR /src
COPY main.go .          
RUN go mod init example.com/sre-app
RUN go mod tidy || true
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /out/sre-app ./main.go

FROM gcr.io/distroless/base-debian12
USER 10001:10001
COPY --from=build /out/sre-app /sre-app
EXPOSE 8080
ENV PORT=8080
ENTRYPOINT ["/sre-app"]
