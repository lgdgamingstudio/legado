@echo off
title LEGADO - servidor de teste
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ferramentas\servidor.ps1" -Abrir
