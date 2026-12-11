# Criterios de calidad y limpieza analítica

La tabla `bixi_trips` conserva los valores de origen tipados y no elimina viajes por nulos ni por duración. La vista `bixi_completed_trips_clean` se usa solo al estudiar duración: requiere hora de fin, duración positiva y duración de hasta 24 horas. El límite excluye errores evidentes de duración/transcripción sin borrar esos viajes del registro original; conviene contrastar la distribución y el límite con el equipo antes de tratarlo como una regla operacional de BIXI.

| Medida | Viajes |
| --- | ---: |
| Total en la ventana | 19,156,866 |
| Sin estación de salida | 3 |
| Sin coordenadas de salida | 3 |
| Sin hora de fin | 73,386 |
| Sin estación de llegada | 73,391 |
| Duración no positiva | 0 |
| Duración superior a 24 horas | 5,794 |
| Duración positiva (con fin) | 19,083,480 |
| Incluidos en análisis de duración | 19,077,686 (99.59%) |

Los nulos de destino/fin no invalidan un viaje iniciado y se conservan para los recuentos de demanda. Las métricas de descartes de la ETL se publican por motivo y mes en `rejected_by_month.csv`; esos descartes no son lo mismo que los viajes excluidos de la vista analítica de duración.
