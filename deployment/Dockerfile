FROM python:3.12-alpine
WORKDIR /srv/app
COPY README.md /srv/app/README.md
COPY deployment/health-server.py /srv/app/health-server.py
ENV PORT=8080
EXPOSE 8080
HEALTHCHECK --interval=5s --timeout=2s --retries=5 CMD wget -qO- http://127.0.0.1:8080/health >/dev/null || exit 1
CMD ["python", "/srv/app/health-server.py"]
