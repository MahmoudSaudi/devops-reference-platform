{{/* Expand the chart name. */}}
{{- define "shortener.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/* Fully qualified resource name: <release>-<chart>. */}}
{{- define "shortener.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- if contains $name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/* Per-service names. */}}
{{- define "shortener.apiName" -}}
{{- printf "%s-api" (include "shortener.fullname" .) -}}
{{- end -}}

{{- define "shortener.redirectName" -}}
{{- printf "%s-redirect" (include "shortener.fullname" .) -}}
{{- end -}}

{{- define "shortener.postgresName" -}}
{{- printf "%s-postgres" (include "shortener.fullname" .) -}}
{{- end -}}

{{- define "shortener.nginxName" -}}
{{- printf "%s-nginx" (include "shortener.fullname" .) -}}
{{- end -}}

{{- define "shortener.secretName" -}}
{{- printf "%s-db" (include "shortener.fullname" .) -}}
{{- end -}}

{{/* Common labels. */}}
{{- define "shortener.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
app.kubernetes.io/name: {{ include "shortener.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: devops-reference-platform
{{- end -}}

{{/* Selector labels - same on every pod for matching. */}}
{{- define "shortener.selectorLabels" -}}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}
