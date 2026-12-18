{{/* vim: set filetype=mustache: */}}
{{/*
Expand the name of the chart.
*/}}
{{- define "hyrax.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "hyrax.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "hyrax.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels
*/}}
{{- define "hyrax.labels" -}}
helm.sh/chart: {{ include "hyrax.chart" . }}
{{ include "hyrax.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{/*
Selector labels
*/}}
{{- define "hyrax.selectorLabels" -}}
app.kubernetes.io/name: {{ include "hyrax.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Worker Selector labels
*/}}
{{- define "hyrax.workerSelectorLabels" -}}
app.kubernetes.io/name: {{ include "hyrax.name" . }}-worker
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Nginx Selector labels
*/}}
{{- define "hyrax.nginxSelectorLabels" -}}
app.kubernetes.io/name: nginx
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Create the name of the service account to use
*/}}
{{- define "hyrax.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "hyrax.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Create default fully qualified service names.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
*/}}
{{- define "hyrax.fcrepo.fullname" -}}
{{- printf "%s-%s" .Release.Name "fcrepo" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.fcrepo.host" -}}
{{- if .Values.fcrepo.enabled }}
{{- include "hyrax.fcrepo.fullname" . }}
{{- else }}
{{- .Values.externalFcrepoHost | default "NO_FCREPO_HOST_DEFINED" }}
{{- end }}
{{- end -}}


{{/*
Create default fully qualified service names.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
*/}}
{{- define "hyrax.fits.fullname" -}}
{{- printf "%s-%s" .Release.Name "fits" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.fits.host" -}}
{{- if .Values.fits.enabled }}
{{- include "hyrax.fits.fullname" . }}
{{- else }}
{{- .Values.externalFitsHost | default "NO_FITS_HOST_DEFINED" }}
{{- end }}
{{- end -}}

{{- define "hyrax.memcached.fullname" -}}
{{- printf "%s-%s" .Release.Name "memcached" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.minio.fullname" -}}
{{- printf "%s-%s" .Release.Name "minio" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.postgresql.fullname" -}}
{{- printf "%s-%s" .Release.Name "postgresql" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.postgresql.host" -}}
{{- if .Values.postgresql.enabled }}
{{- include "hyrax.postgresql.fullname" . }}
{{- else }}
{{- .Values.externalPostgresql.host }}
{{- end }}
{{- end -}}

{{- define "hyrax.postgresql.database" -}}
{{- if .Values.postgresql.enabled }}
{{- .Values.postgresql.auth.database }}
{{- else }}
{{- .Values.externalPostgresql.database | default ( include "hyrax.fullname" . ) }}
{{- end }}
{{- end -}}

{{- define "hyrax.postgresql.username" -}}
{{- if .Values.postgresql.enabled }}
{{- .Values.postgresql.auth.username }}
{{- else }}
{{- .Values.externalPostgresql.username | default "postgres" }}
{{- end }}
{{- end -}}

{{- define "hyrax.postgresql.password" -}}
{{- if .Values.postgresql.enabled }}
{{- .Values.postgresql.auth.password }}
{{- else }}
{{- .Values.externalPostgresql.password }}
{{- end }}
{{- end -}}

{{- define "hyrax.postgresql.port" -}}
{{- if .Values.postgresql.enabled }}
{{- .Values.postgresql.containerPorts.postgresql | default 5432 }}
{{- else }}
{{- .Values.externalPostgresql.port | default 5432 }}
{{- end }}
{{- end -}}

{{- define "hyrax.postgresql.url" -}}
{{- $base := printf "postgresql://%s:%s@%s/%s" ( include "hyrax.postgresql.username" . ) ( include "hyrax.postgresql.password" . ) ( include "hyrax.postgresql.host" . ) ( include "hyrax.postgresql.database" . ) -}}
{{- if regexMatch "^[0-9]+$" ( .Values.postgresql.pool | toString ) -}}
{{- printf "%s?pool=%d" $base ( .Values.postgresql.pool | int ) -}}
{{- else -}}
{{- $base -}}
{{- end -}}
{{- end -}}

{{- define "hyrax.redis.fullname" -}}
{{- printf "%s-%s" .Release.Name "redis" | trunc 63 | trimSuffix "-" -}}
{{- end -}}


{{- define "hyrax.solr.fullname" -}}
{{- printf "%s-%s" .Release.Name "solr" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.solr.host" -}}
{{- if .Values.solr.enabled }}
{{- include "hyrax.solr.fullname" . }}
{{- else }}
{{- .Values.externalSolrHost }}
{{- end }}
{{- end -}}

{{- define "hyrax.solr.collectionName" -}}
{{- if .Values.solr.enabled }}
{{- .Values.solr.collection | default "hyrax" }}
{{- else }}
{{- .Values.externalSolrCollection | default "hyrax" }}
{{- end }}
{{- end -}}

{{- define "hyrax.solr.username" -}}
{{- if .Values.solr.enabled }}
{{- .Values.solr.auth.adminUsername }}
{{- else }}
{{- .Values.externalSolrUser }}
{{- end }}
{{- end -}}

{{- define "hyrax.solr.password" -}}
{{- if .Values.solr.enabled }}
{{- .Values.solr.auth.adminPassword }}
{{- else }}
{{- .Values.externalSolrPassword }}
{{- end }}
{{- end -}}

{{- define "hyrax.solr.port" -}}
{{- if .Values.solr.enabled }}
{{- .Values.solr.containerPorts.http | default 8983 }}
{{- else }}
{{- .Values.externalSolrPort }}
{{- end }}
{{- end -}}

{{- define "hyrax.solr.url" -}}
{{- printf "http://%s:%s@%s:%s/solr/%s" (include "hyrax.solr.username" .) (include "hyrax.solr.password" .) (include "hyrax.solr.host" .) (include "hyrax.solr.port" .) (include "hyrax.solr.collectionName" .)  -}}
{{- end -}}

{{- define "hyrax.zk.fullname" -}}
{{- printf "%s-%s" .Release.Name "zookeeper" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.redis.host" -}}
{{- printf "%s-master" (include "hyrax.redis.fullname" .) -}}
{{- end -}}

{{- define "hyrax.redis.url" -}}
{{- printf "redis://:%s@%s:%s" .Values.redis.auth.password (include "hyrax.redis.host" .) "6379/0" -}}
{{- end -}}

{{- define "hyrax.nginx.host" -}}
{{- printf "%s-%s" .Release.Name "nginx" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hyrax.sharedPvcAccessModes" -}}
{{- if .Values.worker.enabled }}
accessModes:
  - ReadWriteMany
{{- else }}
accessModes:
  - ReadWriteOnce
{{- end }}
{{- end -}}

{{/*
Env shared by the -env ConfigMap and the db setup hook.
*/}}
{{- define "hyrax.envData" -}}
{{- if (or .Values.fits.enabled .Values.externalFits.enabled) }}
CH12N_TOOL: "fits_servlet"
{{- else }}
CH12N_TOOL: "fits"
{{- end }}
DB_HOST: {{ template "hyrax.postgresql.host" . }}
DB_PORT: {{ include "hyrax.postgresql.port" . | quote }}
DB_USERNAME: {{ template "hyrax.postgresql.database" . }}
{{- if .Values.memcached.enabled }}
MEMCACHED_HOST: {{ template "hyrax.memcached.fullname" . }}
{{- end }}
{{- if .Values.derivativesVolume.enabled }}
HYRAX_BRANDING_PATH: "/app/samvera/branding"
HYRAX_DERIVATIVES_PATH: "/app/samvera/derivatives"
HYRAX_CACHE_PATH: "/app/samvera/file_cache"
HYRAX_UPLOAD_PATH: "/app/samvera/uploads"
{{- end }}
RACK_ENV: production
RAILS_ENV: production
{{- if .Values.redis.enabled }}
REDIS_HOST: {{ template "hyrax.redis.host" . }}
{{- end }}
FCREPO_HOST: {{ template "hyrax.fcrepo.host" . }}
FCREPO_BASE_PATH: {{ .Values.fcrepoBasePathOverride | default (printf "/%s" (include "hyrax.fullname" .)) | quote }}
FCREPO_PORT: {{ .Values.fcrepo.servicePort | default 8080 | quote }}
FCREPO_REST_PATH: {{ .Values.fcrepo.restPath | default "rest" }}
{{- if .Values.fits.enabled }}
FITS_SERVLET_URL: http://{{ template "hyrax.fits.host" . }}:{{ .Values.fits.servicePort | default 8080 }}{{ .Values.fits.subPath | default "/fits" }}
{{- else if .Values.externalFits.enabled }}
FITS_SERVLET_URL: {{ .Values.externalFits.url }}
{{- end }}
REDIS_PROVIDER: SIDEKIQ_REDIS_URL
{{- if .Values.minio.enabled }}
MINIO_ENDPOINT: {{ template "hyrax.minio.fullname" . }}
{{- end }}
SKIP_HYRAX_ENGINE_SEED: {{  .Values.skipHyraxEngineSeed | default 0 | quote }}
SOLR_ADMIN_USER: {{ template "hyrax.solr.username" . }}
SOLR_COLLECTION_NAME: {{ template "hyrax.solr.collectionName" . }}
SOLR_CONFIGSET_NAME: {{ template "hyrax.fullname" . }}
SOLR_HOST: {{ template "hyrax.solr.host" . }}
SOLR_PORT: {{ include "hyrax.solr.port" . | quote}}
SOLR_URL: {{ template "hyrax.solr.url" . }}
{{- end -}}

{{/*
Secret data shared by the release Secret and the db setup hook.
*/}}
{{- define "hyrax.secretData" -}}
SECRET_KEY_BASE: {{ randAlphaNum 20 | b64enc | quote }}
DB_PASSWORD: {{ include "hyrax.postgresql.password" . | b64enc }}
DATABASE_URL: {{ include "hyrax.postgresql.url" . | b64enc }}
{{- if .Values.minio.enabled }}
MINIO_ACCESS_KEY: {{ .Values.minio.auth.rootUser | b64enc}}
MINIO_SECRET_KEY: {{ .Values.minio.auth.rootPassword | b64enc}}
{{- end }}
{{- if not .Values.solrExistingSecret }}
SOLR_ADMIN_PASSWORD: {{ include "hyrax.solr.password" . | b64enc }}
{{- end }}
{{- if .Values.redis.enabled }}
REDIS_PASSWORD: {{ .Values.redis.auth.password | b64enc}}
SIDEKIQ_REDIS_URL: {{ include "hyrax.redis.url" . | b64enc }}
{{- end }}
{{- end -}}
