{{/*
Zajednički labeli za sve objekte. Koristi se kao: {{ include "shortener.labels" . }}
*/}}
{{- define "shortener.labels" -}}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}
