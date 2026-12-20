FROM alpine:3.23

RUN apk add --no-cache sqlite

WORKDIR /demo
COPY 01_schema.sql 02_seed.sql 03_queries.sql docker/demo.sh ./

USER nobody
ENTRYPOINT ["sh", "./demo.sh"]
CMD ["all"]
