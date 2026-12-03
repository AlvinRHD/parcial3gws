#!/bin/bash

cd ~/univo-cloud-parcial || exit 1

while true; do

    # Estado de los contenedores
    docker ps -a \
        --filter "label=com.docker.compose.project=univo-cloud-parcial" \
        --format '{{.Names}}|{{.Status}}' \
        > monitoreo/estados.tmp

    # Consumo de CPU y memoria
    ids=$(docker compose ps -q)

    if [ -n "$ids" ]; then
        docker stats --no-stream \
            --format '{{.Name}}|{{.CPUPerc}}|{{.MemUsage}}' \
            $ids > monitoreo/recursos.tmp 2>/dev/null
    else
        : > monitoreo/recursos.tmp
    fi

    # Calcular metricas de las ultimas 50 solicitudes
    if [ -r logs/nginx/access.log ]; then

        read -r hits misses total promedio < <(
            tail -n 50 logs/nginx/access.log | awk '
            {
                for (i = 1; i <= NF; i++) {

                    if ($i == "cache=HIT") hits++
                    if ($i == "cache=MISS") misses++

                    if ($i ~ /^tiempo=/) {
                        split($i, dato, "=")
                        suma += dato[2]
                        total++
                    }
                }
            }
            END {
                if (total > 0)
                    promedio = suma * 1000 / total

                printf "%d %d %d %.2f\n", hits, misses, total, promedio
            }'
        )

    else
        hits=0
        misses=0
        total=0
        promedio=0
    fi

    # Porcentaje de aciertos de cache
    tasa=$(awk -v h="$hits" -v m="$misses" '
        BEGIN {
            if (h + m > 0)
                printf "%.1f", h * 100 / (h + m)
            else
                print "0.0"
        }'
    )

    # Mostrar el dashboard en Ubuntu
    clear

    echo "=========================================="
    echo "       UNIVO CLOUD SERVICES"
    echo "       DASHBOARD DE MONITOREO"
    echo "=========================================="
    echo "Fecha: $(date '+%d/%m/%Y %H:%M:%S')"
    echo
    echo "Solicitudes analizadas: $total"
    echo "Latencia promedio: $promedio ms"
    echo "Cache HIT: $hits"
    echo "Cache MISS: $misses"
    echo "Tasa de aciertos: $tasa%"
    echo
    echo "ESTADO DE LOS CONTENEDORES"
    echo "------------------------------------------"

    filas_estado=""

    while IFS='|' read -r nombre estado; do
        echo "$nombre - $estado"

        filas_estado="$filas_estado
        <tr>
            <td>$nombre</td>
            <td>$estado</td>
        </tr>"
    done < monitoreo/estados.tmp

    echo
    echo "CONSUMO DE CPU Y MEMORIA"
    echo "------------------------------------------"

    filas_recursos=""

    while IFS='|' read -r nombre cpu memoria; do
        echo "$nombre | CPU: $cpu | RAM: $memoria"

        filas_recursos="$filas_recursos
        <tr>
            <td>$nombre</td>
            <td>$cpu</td>
            <td>$memoria</td>
        </tr>"
    done < monitoreo/recursos.tmp

    # Generar el dashboard HTML
    cat > monitoreo/reporte.html <<EOF
<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta http-equiv="refresh" content="5">

    <title>UNIVO Cloud - Monitoreo</title>

    <style>
        body {
            font-family: Arial, sans-serif;
            background: #f5f6f8;
            color: #222;
            margin: 30px;
        }

        .contenedor {
            max-width: 1000px;
            margin: auto;
        }

        h1, .fecha {
            text-align: center;
        }

        .tarjetas {
            display: flex;
            flex-wrap: wrap;
            gap: 15px;
            margin: 30px 0;
        }

        .tarjeta {
            flex: 1;
            min-width: 160px;
            background: white;
            padding: 20px;
            border: 1px solid #ddd;
            border-radius: 10px;
            text-align: center;
        }

        .numero {
            font-size: 26px;
            font-weight: bold;
            color: #205fa2;
        }

        table {
            width: 100%;
            border-collapse: collapse;
            background: white;
            margin-bottom: 30px;
        }

        th, td {
            padding: 12px;
            border-bottom: 1px solid #ddd;
            text-align: left;
        }

        th {
            background: #243c55;
            color: white;
        }
    </style>
</head>

<body>
    <div class="contenedor">
        <h1>UNIVO Cloud Services</h1>
        <p class="fecha">Dashboard de infraestructura web</p>
        <p class="fecha">Actualizado: $(date '+%d/%m/%Y %H:%M:%S')</p>

        <div class="tarjetas">
            <div class="tarjeta">
                <h3>Latencia promedio</h3>
                <div class="numero">$promedio ms</div>
            </div>

            <div class="tarjeta">
                <h3>Cache HIT</h3>
                <div class="numero">$tasa%</div>
            </div>

            <div class="tarjeta">
                <h3>Solicitudes</h3>
                <div class="numero">$total</div>
            </div>

            <div class="tarjeta">
                <h3>Cache MISS</h3>
                <div class="numero">$misses</div>
            </div>
        </div>

        <h2>Estado de los contenedores</h2>
        <table>
            <tr>
                <th>Contenedor</th>
                <th>Estado</th>
            </tr>
            $filas_estado
        </table>

        <h2>Uso de recursos</h2>
        <table>
            <tr>
                <th>Contenedor</th>
                <th>CPU</th>
                <th>Memoria</th>
            </tr>
            $filas_recursos
        </table>

        <p class="fecha">Actualizacion automatica cada 5 segundos</p>
    </div>
</body>
</html>
EOF

    sleep 5
done
