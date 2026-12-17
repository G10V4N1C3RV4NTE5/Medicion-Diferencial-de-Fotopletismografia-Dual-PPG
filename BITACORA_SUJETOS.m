%% Registro Incremental en Bitacora_P2_Sujetos.csv 
% Autor / Alumno: Juan Giovani Landa Cervantes (JGLC)
clear; clc;

archivo_csv = 'Bitacora_P2_Sujetos.csv';

% --- Datos del voluntario (N = 6: 3 H / 3 M, sin duplicados) ---
ID_Sujeto     = "P2_JGLC_SUJ01";   % Cambiar de SUJ01 a SUJ06 en cada toma
Iniciales     = "JGLC";            % Iniciales del voluntario que estás midiendo
Edad          = 21;                % Edad en años
Sexo          = "H";               % "H" o "M" (balance 3 H / 3 M)
Estatura_cm   = 170.0;             % Estatura en centímetros [cm]
Peso_kg       = 70.0;              % Peso en kilogramos [kg]
Long_Brazo_cm = 75.0;              % Horquilla esternal -> punta dedo índice derecho [cm]
Long_Oreja_cm = 18.0;              % Horquilla esternal -> borde inferior lóbulo oreja derecha [cm]

% Lecturas del baumanómetro digital (brazo izquierdo) en cada etapa
SBP1 = 115;  DBP1 = 75;  FC1 = 72; % Etapa 1: Reposo basal (disparar a t = 140 s)
SBP2 = 118;  DBP2 = 76;  FC2 = 74; % Etapa 2: Elevación de piernas (disparar a t = 280 s)
SBP3 = 132;  DBP3 = 85;  FC3 = 88; % Etapa 3: Handgrip isométrico (soltar y disparar a t = 455 s)

assert(Long_Brazo_cm > Long_Oreja_cm, 'Long_Brazo_cm debe ser mayor que Long_Oreja_cm.');

nueva_fila = table(ID_Sujeto, Iniciales, Edad, Sexo, Estatura_cm, Peso_kg, ...
    Long_Brazo_cm, Long_Oreja_cm, SBP1, DBP1, FC1, SBP2, DBP2, FC2, SBP3, DBP3, FC3);

if isfile(archivo_csv)
    Bitacora_P2 = readtable(archivo_csv, 'TextType', 'string');
    idx_existente = find(Bitacora_P2.ID_Sujeto == ID_Sujeto);

    if ~isempty(idx_existente)
        Bitacora_P2(idx_existente(1), :) = nueva_fila;
        fprintf('[JGLC] Registro actualizado para "%s" (se conservaron los demás voluntarios).\n', ID_Sujeto);
    else
        Bitacora_P2 = [Bitacora_P2; nueva_fila];
        fprintf('[JGLC] Nuevo registro "%s" agregado al final de la bitácora.\n', ID_Sujeto);
    end
else
    Bitacora_P2 = nueva_fila;
    fprintf('[JGLC] Archivo creado con el primer registro: "%s".\n', ID_Sujeto);
end

writetable(Bitacora_P2, archivo_csv, 'Delimiter', ',', 'Encoding', 'UTF-8');

fprintf('\nTotal de voluntarios guardados en %s: %d\n', archivo_csv, height(Bitacora_P2));
disp(Bitacora_P2);