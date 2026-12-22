# Windows PowerShell. Запускать из корня репозитория после установки PostgreSQL.
param([string]$Database = "pvz_course", [string]$User = "postgres", [string]$HostName = "localhost")
$ErrorActionPreference = 'Stop'
$files = @('project/sql/01_schema.sql','project/sql/02_seed.sql','project/tests/01_positive.sql','project/tests/02_negative.sql')
foreach ($file in $files) {
  & psql -h $HostName -U $User -d $Database -v ON_ERROR_STOP=1 -f $file
  if ($LASTEXITCODE -ne 0) { throw "psql returned $LASTEXITCODE for $file" }
}
Write-Host "SQL scripts finished without psql errors."
