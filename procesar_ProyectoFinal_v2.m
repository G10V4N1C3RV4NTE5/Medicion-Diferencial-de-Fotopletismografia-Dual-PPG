%% ========================================================================
%  PROYECTO FINAL: Procesamiento Dual-PPG + ECG y Regresiones de PA  (v2)
%  Autor / Alumno: Juan Giovani Landa Cervantes (JGLC)
%  Requisitos: Signal Processing Toolbox (pwelch, bandpower, xcorr, findpeaks)
%
%  CAMBIOS RESPECTO A v1
%   1) POLARIDAD: el MAX30102 en reflexion entrega cuentas IR que BAJAN
%      cuando llega el pulso (mas sangre = mas absorcion). Se invierte el PPG
%      (POLARIDAD_PPG = -1) para que el pie de onda sea el maximo de dPPG/dt,
%      tal como lo asume el enunciado. Sin esto el "pie" caia en la subida
%      lenta diastolica y los intervalos salian con DE de 100+ ms.
%   2) CALIDAD POR ETAPA: SNR (Welch) y periodicidad R_ac en la MISMA ventana
%      de 40 s que se analiza, no solo en el registro completo de 500 s.
%      Una ventana es "valida" si SNR >= 12 dB y R_ac >= 0.40 en ambos PPG.
%   3) Ventanas de busqueda del pie de onda acotadas (oreja y dedo).
%   4) Pruebas t pareadas E2-E1 y E3-E1, regresion grupal con M = 18 y solo
%      con ventanas validas, regresiones individuales con signo de pendiente.
%   5) Figuras: dispersion, residuales (DeltaPTT y PAT) y evidencia de polaridad.
%  Archivos necesarios en la misma carpeta:
%    - Bitacora_P2_Sujetos.csv  y  P2_JGLC_SUJ01.csv ... P2_JGLC_SUJ06.csv
% =========================================================================
clear; clc; close all;

archivo_bitacora = 'Bitacora_P2_Sujetos.csv';
assert(isfile(archivo_bitacora), 'No se encontró %s en la carpeta actual.', archivo_bitacora);

bitacora = readtable(archivo_bitacora, 'TextType', 'string');
N_suj    = height(bitacora);
fs       = 1000;

POLARIDAD_PPG = -1;     % -1: MAX30102 en reflexion (cuentas bajan con el pulso)
UMBRAL_SNR    = 12;     % dB (criterio del enunciado para PPG)
UMBRAL_RAC    = 0.40;   % periodicidad minima (misma que Guardar_ProyectoFinal.m)
VENT_S        = 40;     % ventana de analisis al final de cada etapa [s]

% Filtros pasa-banda Butterworth de 4.º orden (fase cero con filtfilt)
[z_p, p_p, k_p] = butter(4, [0.5 15] / (fs/2), 'bandpass');
[sos_ppg, g_ppg] = zp2sos(z_p, p_p, k_p);
[z_e, p_e, k_e] = butter(4, [0.5 35] / (fs/2), 'bandpass');
[sos_ecg, g_ecg] = zp2sos(z_e, p_e, k_e);

calidad_rows = [];
etapa_rows   = [];
ens_t = (-100:699)';  ens = struct('ok', false);   % conjunto para Fig. 3
suj_ens = min(2, N_suj);

for i = 1:N_suj
    sid = bitacora.ID_Sujeto(i);
    archivo_csv = sid + ".csv";
    assert(isfile(archivo_csv), 'Falta el archivo %s', archivo_csv);
    fprintf('Procesando %s...\n', archivo_csv);

    data = readtable(archivo_csv, 'CommentStyle', '#');
    t_s       = double(data.Tiempo_us) * 1e-6;
    t_s       = t_s - t_s(1);
    etapa     = double(data.Etapa);
    ecg       = double(data.ECG);
    oreja_zoh = double(data.PPG_OREJA_IR);
    dedo_zoh  = double(data.PPG_DEDO_IR);

    % 1. Rejilla uniforme a 1000 Hz (eliminando ZOH en ambas PPG)
    t_unif   = (t_s(1) : 1/fs : t_s(end))';
    ecg_1k   = interp1(t_s, ecg,   t_unif, 'pchip');
    etapa_1k = interp1(t_s, etapa, t_unif, 'nearest');

    idx_o = [true; diff(oreja_zoh) ~= 0];
    idx_d = [true; diff(dedo_zoh)  ~= 0];
    [t_o_u, uo] = unique(t_s(idx_o));
    v_o_u       = oreja_zoh(idx_o); v_o_u = v_o_u(uo);
    [t_d_u, ud] = unique(t_s(idx_d));
    v_d_u       = dedo_zoh(idx_d);  v_d_u = v_d_u(ud);
    ppg_o_1k = interp1(t_o_u, v_o_u, t_unif, 'spline');
    ppg_d_1k = interp1(t_d_u, v_d_u, t_unif, 'spline');

    % 2. Control de calidad GLOBAL: SNR (dB) con PSD de Welch (Hanning 4 s, 50 %)
    win = hanning(4000);
    [Pe, f_psd] = pwelch(detrend(ecg_1k),   win, 2000, 4096, fs);
    [Po, ~]     = pwelch(detrend(ppg_o_1k), win, 2000, 4096, fs);
    [Pd, ~]     = pwelch(detrend(ppg_d_1k), win, 2000, 4096, fs);
    snr_ecg = 10 * log10(bandpower(Pe, f_psd, [0.5 35], 'psd') / bandpower(Pe, f_psd, [40 100], 'psd'));
    snr_o   = 10 * log10(bandpower(Po, f_psd, [0.5 12], 'psd') / bandpower(Po, f_psd, [15 35],  'psd'));
    snr_d   = 10 * log10(bandpower(Pd, f_psd, [0.5 12], 'psd') / bandpower(Pd, f_psd, [15 35],  'psd'));
    calidad_rows = [calidad_rows; table(sid, snr_ecg, snr_o, snr_d, ...
        'VariableNames', {'ID_Sujeto', 'SNR_ECG_dB', 'SNR_Oreja_dB', 'SNR_Dedo_dB'})];

    % 3. Filtrado de fase cero, correccion de polaridad y primera derivada
    ecg_f   = filtfilt(sos_ecg, g_ecg, detrend(ecg_1k));
    o_raw_f = filtfilt(sos_ppg, g_ppg, detrend(ppg_o_1k));   % polaridad cruda
    d_raw_f = filtfilt(sos_ppg, g_ppg, detrend(ppg_d_1k));
    o_f = POLARIDAD_PPG * o_raw_f;                           % subida sistolica = positiva
    d_f = POLARIDAD_PPG * d_raw_f;
    do_dt = gradient(o_f, 1/fs);
    dd_dt = gradient(d_f, 1/fs);

    % Deteccion de picos R en ECG
    [~, r_peaks] = findpeaks(ecg_f, 'MinPeakDistance', round(0.45*fs), ...
                             'MinPeakProminence', 0.35*std(ecg_f));

    dL_m = (bitacora.Long_Brazo_cm(i) - bitacora.Long_Oreja_cm(i)) * 0.01;

    % 4. Extraccion latido a latido en los ultimos 40 s de cada etapa
    for stg = [1, 2, 3]
        idx_stg = find(etapa_1k == stg);
        if isempty(idx_stg), continue; end
        t_end_stg = t_unif(idx_stg(end));
        w_idx = find(t_unif >= (t_end_stg - VENT_S) & t_unif <= t_end_stg);
        r_in_w = r_peaks(t_unif(r_peaks) >= (t_end_stg - VENT_S) & t_unif(r_peaks) <= t_end_stg);

        % 4a. Calidad EN LA VENTANA analizada
        [Pow, fw] = pwelch(detrend(ppg_o_1k(w_idx)), win, 2000, 4096, fs);
        [Pdw, ~]  = pwelch(detrend(ppg_d_1k(w_idx)), win, 2000, 4096, fs);
        snr_o_w = 10*log10(bandpower(Pow, fw, [0.5 12], 'psd') / bandpower(Pow, fw, [15 35], 'psd'));
        snr_d_w = 10*log10(bandpower(Pdw, fw, [0.5 12], 'psd') / bandpower(Pdw, fw, [15 35], 'psd'));
        rac_o = periodicidadPPG(o_f(w_idx), fs);
        rac_d = periodicidadPPG(d_f(w_idx), fs);
        valida = (snr_o_w >= UMBRAL_SNR) && (snr_d_w >= UMBRAL_SNR) && ...
                 (rac_o >= UMBRAL_RAC)   && (rac_d >= UMBRAL_RAC);

        % 4b. Intervalos por latido
        pat_l = []; dptt_l = []; pwv_l = [];
        for k = 1:numel(r_in_w)
            rp = r_in_w(k);
            i0_p = rp + round(0.04*fs); i1_p = min(numel(t_unif), rp + round(0.40*fs));
            i0_d = rp + round(0.08*fs); i1_d = min(numel(t_unif), rp + round(0.55*fs));
            if i1_p <= i0_p || i1_d <= i0_d, continue; end
            [~, mp] = max(do_dt(i0_p:i1_p)); foot_p = i0_p + mp - 1;
            [~, md] = max(dd_dt(i0_d:i1_d)); foot_d = i0_d + md - 1;
            if foot_d <= foot_p, continue; end
            pat_d = t_unif(foot_d) - t_unif(rp);
            d_ptt = t_unif(foot_d) - t_unif(foot_p);
            if pat_d >= 0.10 && pat_d <= 0.70 && d_ptt >= 0.02 && d_ptt <= 0.45
                pat_l(end+1,1)  = pat_d;      %#ok<AGROW> [s]
                dptt_l(end+1,1) = d_ptt;      %#ok<AGROW> [s]
                pwv_l(end+1,1)  = dL_m/d_ptt; %#ok<AGROW> [m/s]
            end
            % Conjunto de latidos para la Fig. 3 (evidencia de polaridad)
            if i == suj_ens && stg == 1 && rp + ens_t(end) <= numel(t_unif) && rp + ens_t(1) >= 1
                if ~ens.ok
                    ens = struct('ok', true, 'o', [], 'd', [], 'e', [], 'sid', sid);
                end
                ens.o(end+1,:) = o_raw_f(rp + ens_t)';
                ens.d(end+1,:) = d_raw_f(rp + ens_t)';
                ens.e(end+1,:) = ecg_f(rp + ens_t)';
            end
        end

        sbp_val = bitacora.(sprintf('SBP%d', stg))(i);
        dbp_val = bitacora.(sprintf('DBP%d', stg))(i);
        fc_val  = bitacora.(sprintf('FC%d',  stg))(i);

        etapa_rows = [etapa_rows; table(sid, stg, numel(pat_l), ...
            mean(pat_l), std(pat_l), mean(dptt_l), std(dptt_l), ...
            mean(pwv_l), std(pwv_l), sbp_val, dbp_val, fc_val, ...
            snr_o_w, snr_d_w, rac_o, rac_d, valida, ...
            'VariableNames', {'ID_Sujeto','Etapa','Latidos', ...
            'PAT_s','PAT_std_s','dPTT_s','dPTT_std_s', ...
            'PWV_mps','PWV_std_mps','SBP','DBP','FC', ...
            'SNR_Oreja_Vent','SNR_Dedo_Vent','Rac_Oreja','Rac_Dedo','Valida'})];
    end
end

fprintf('\n=== CONTROL DE CALIDAD GLOBAL (SNR en dB, criterio PPG >= 12 dB) ===\n');
disp(calidad_rows);

fprintf('\n=== CALIDAD POR VENTANA (ultimos 40 s de cada etapa) ===\n');
disp(etapa_rows(:, {'ID_Sujeto','Etapa','Latidos','SNR_Oreja_Vent','SNR_Dedo_Vent','Rac_Oreja','Rac_Dedo','Valida'}));
fprintf('Ventanas NO validas: %d de %d\n', sum(~etapa_rows.Valida), height(etapa_rows));

%% 5. Resumen por etapa (todas las ventanas y solo las validas)
for modo = ["TODAS", "VALIDAS"]
    if modo == "TODAS", E = etapa_rows; else, E = etapa_rows(etapa_rows.Valida, :); end
    fprintf('\n=== RESUMEN POR ETAPA (%s; media ± std entre sujetos) ===\n', modo);
    for stg = [1, 2, 3]
        sub = E(E.Etapa == stg, :);
        if height(sub) < 2, fprintf('Etapa %d | n = %d (insuficiente)\n', stg, height(sub)); continue; end
        fprintf('Etapa %d (n=%d) | PAT = %.1f ± %.1f ms | dPTT = %.1f ± %.1f ms | PWV = %.2f ± %.2f m/s | SBP = %.1f ± %.1f | DBP = %.1f ± %.1f\n', ...
            stg, height(sub), mean(sub.PAT_s)*1000, std(sub.PAT_s)*1000, ...
            mean(sub.dPTT_s)*1000, std(sub.dPTT_s)*1000, ...
            mean(sub.PWV_mps), std(sub.PWV_mps), ...
            mean(sub.SBP), std(sub.SBP), mean(sub.DBP), std(sub.DBP));
    end
end

%% 5b. Pruebas t pareadas por sujeto (E2-E1 y E3-E1), N = 6
fprintf('\n=== CAMBIOS PAREADOS RESPECTO A E1 (t de Student, N = %d) ===\n', N_suj);
vars_t = {'PAT_s','dPTT_s','SBP','DBP'};
for vi = 1:numel(vars_t)
    esc = 1; if startsWith(vars_t{vi}, {'PAT','dPTT'}), esc = 1000; end
    x1 = etapa_rows.(vars_t{vi})(etapa_rows.Etapa == 1) * esc;
    for s2 = [2 3]
        xs = etapa_rows.(vars_t{vi})(etapa_rows.Etapa == s2) * esc;
        [dm, pval] = tPareada(xs - x1);
        fprintf('%-6s E%d-E1: media = %+7.1f | p = %.3f\n', vars_t{vi}, s2, dm, pval);
    end
end

%% 6. Regresiones grupales: M = 18 y solo ventanas validas
targets = {'SBP', 'DBP'};
preds   = {'dPTT_s', 'PAT_s'};
for sel = ["TODAS", "VALIDAS"]
    if sel == "TODAS", E = etapa_rows; else, E = etapa_rows(etapa_rows.Valida, :); end
    fprintf('\n=== REGRESIONES GRUPALES (%s, M = %d) ===\n', sel, height(E));
    for ti = 1:2
        y = E.(targets{ti});
        for pj = 1:2
            x_lin = E.(preds{pj});
            [p_lin, r2_lin, rmse_lin] = ajustarOLS(x_lin, y);
            [p_log, r2_log, rmse_log] = ajustarOLS(log(x_lin), y);
            fprintf('%s ~ %s (Lineal): y = %.2f*x + %.2f | R2 = %.3f | RMSE = %.2f mmHg\n', ...
                targets{ti}, preds{pj}, p_lin(1), p_lin(2), r2_lin, rmse_lin);
            fprintf('%s ~ ln(%s) (Log) : y = %.2f*ln(x) + %.2f | R2 = %.3f | RMSE = %.2f mmHg\n', ...
                targets{ti}, preds{pj}, p_log(1), p_log(2), r2_log, rmse_log);
        end
    end
end

%% 7. Regresiones individuales (M = 3): TODAS las combinaciones, con signo de pendiente
ind_rows = [];
sujetos_u = unique(etapa_rows.ID_Sujeto, 'stable');
for i = 1:numel(sujetos_u)
    sid = sujetos_u(i);
    grp = etapa_rows(etapa_rows.ID_Sujeto == sid, :);
    limpio = all(grp.Valida);
    for ti = 1:2
        y = grp.(targets{ti});
        for pj = 1:2
            x_lin = grp.(preds{pj});
            [p_l, r2_l, rmse_l] = ajustarOLS(x_lin, y);
            [~,   r2_g, rmse_g] = ajustarOLS(log(x_lin), y);
            ind_rows = [ind_rows; table(sid, string(targets{ti}), string(preds{pj}), ...
                p_l(1), r2_l, rmse_l, r2_g, rmse_g, limpio, ...
                'VariableNames', {'ID_Sujeto','Variable','Predictor','Pendiente_Lin', ...
                'R2_Lin','RMSE_Lin','R2_Log','RMSE_Log','Ventanas_Validas'})]; %#ok<AGROW>
        end
    end
end
fprintf('\n=== REGRESIONES INDIVIDUALES (M = 3; con 2 parametros queda 1 g.l.) ===\n');
disp(ind_rows);

writetable(etapa_rows, 'Resultados_Etapas_JGLC_v2.csv');
writetable(ind_rows,   'Regresiones_Individuales_JGLC_v2.csv');

%% 8. Figuras para el articulo IEEE
v = etapa_rows.Valida;  x_ms = etapa_rows.dPTT_s * 1000;  xp_ms = etapa_rows.PAT_s * 1000;
colE = [0.12 0.47 0.71; 0.17 0.63 0.17; 0.84 0.15 0.16];

% --- Figura 1: intervalos por etapa y dispersion (M = 18)
f1 = figure('Color', 'w', 'Position', [100 100 1150 360]);
subplot(1,3,1); hold on; grid on;
stgs = [1, 2, 3];
pat_m = arrayfun(@(s) mean(etapa_rows.PAT_s(etapa_rows.Etapa==s))*1000,  stgs);
pat_s = arrayfun(@(s) std(etapa_rows.PAT_s(etapa_rows.Etapa==s))*1000,   stgs);
ptt_m = arrayfun(@(s) mean(etapa_rows.dPTT_s(etapa_rows.Etapa==s))*1000, stgs);
ptt_s = arrayfun(@(s) std(etapa_rows.dPTT_s(etapa_rows.Etapa==s))*1000,  stgs);
errorbar(stgs-0.04, pat_m, pat_s, '-o', 'LineWidth', 1.4, 'CapSize', 5, 'DisplayName', 'PAT_{dedo}');
errorbar(stgs+0.04, ptt_m, ptt_s, '-s', 'LineWidth', 1.4, 'CapSize', 5, 'DisplayName', '\DeltaPTT_{dual}');
xticks(stgs); xticklabels({'E1: Reposo', 'E2: Elev. Piernas', 'E3: Handgrip'});
ylabel('Intervalo temporal (ms)'); title('Intervalos por etapa (\mu \pm \sigma, N = 6)');
legend('Location', 'best');

for kk = 1:2
    subplot(1,3,kk+1); hold on; grid on;
    y = etapa_rows.(targets{kk});
    for s = 1:3
        m1 = etapa_rows.Etapa == s & v;   m0 = etapa_rows.Etapa == s & ~v;
        scatter(x_ms(m1), y(m1), 45, colE(s,:), 'filled', 'DisplayName', sprintf('E%d', s));
        if any(m0), scatter(x_ms(m0), y(m0), 60, colE(s,:), 'x', 'LineWidth', 1.5, 'DisplayName', sprintf('E%d (inválida)', s)); end
    end
    [pp, r2, rm] = ajustarOLS(x_ms, y);
    xs = linspace(min(x_ms), max(x_ms), 100);
    plot(xs, polyval(pp, xs), 'k--', 'LineWidth', 1.2, 'HandleVisibility', 'off');
    xlabel('\DeltaPTT_{dual} (ms)'); ylabel([targets{kk} ' referencia (mmHg)']);
    title(sprintf('%s vs \\DeltaPTT_{dual} (R^2=%.2f, RMSE=%.1f)', targets{kk}, r2, rm));
    if kk == 1, legend('Location', 'best', 'FontSize', 7); end
end
saveas(f1, 'Fig1_Intervalos_y_Regresion_v2.png');

% --- Figura 2: residuales del modelo lineal grupal (DeltaPTT y PAT)
f2 = figure('Color', 'w', 'Position', [120 100 900 650]);
xx = {x_ms, xp_ms};  xn = {'\DeltaPTT_{dual}', 'PAT_{dedo}'};
for kk = 1:2
    y = etapa_rows.(targets{kk});
    for pj = 1:2
        subplot(2,2,(kk-1)*2+pj); hold on; grid on;
        [pp, r2, ~] = ajustarOLS(xx{pj}, y);
        res = y - polyval(pp, xx{pj});
        for s = 1:3
            m1 = etapa_rows.Etapa == s & v;   m0 = etapa_rows.Etapa == s & ~v;
            scatter(xx{pj}(m1), res(m1), 40, colE(s,:), 'filled');
            if any(m0), scatter(xx{pj}(m0), res(m0), 60, colE(s,:), 'x', 'LineWidth', 1.5); end
        end
        yline(0, 'k--');
        xlabel([xn{pj} ' (ms)']); ylabel(['Residual ' targets{kk} ' (mmHg)']);
        title(sprintf('%s ~ %s (M = 18, R^2=%.2f)', targets{kk}, xn{pj}, r2));
    end
end
saveas(f2, 'Fig2_Residuales_v2.png');

% --- Figura 3: evidencia de polaridad (promedio alineado a R, sujeto 2, E1)
if ens.ok
    f3 = figure('Color', 'w', 'Position', [140 100 760 560]);
    for pnl = 1:2
        subplot(2,1,pnl); hold on; grid on;
        sg = 1; ttl = 'Señal cruda del MAX30102 (0.5–15 Hz): polaridad invertida';
        if pnl == 2, sg = -1; ttl = 'Señal invertida (-PPG): subida sistólica rápida'; end
        me = mean(ens.e,1)'; plot(ens_t, me/max(abs(me)), 'k', 'DisplayName', 'ECG');
        mo = sg*mean(ens.o,1)'; md = sg*mean(ens.d,1)';
        plot(ens_t, mo/max(abs(mo)), 'LineWidth', 1.5, 'DisplayName', 'Oreja');
        plot(ens_t, md/max(abs(md)), 'LineWidth', 1.5, 'DisplayName', 'Dedo');
        xline(0, 'Color', [0.5 0.5 0.5]); title(ttl); ylabel('Amplitud norm.'); legend('Location', 'northeast');
    end
    xlabel(sprintf('Tiempo tras el pico R (ms) — %s, Etapa 1', ens.sid));
    saveas(f3, 'Fig3_Polaridad_PPG_v2.png');
end
fprintf('\n[OK] CSV _v2 y figuras _v2 guardados en la carpeta actual.\n');

%% --- Funciones auxiliares ---
function [p, r2, rmse] = ajustarOLS(x, y)
    p     = polyfit(x, y, 1);
    y_hat = polyval(p, x);
    ss_res = sum((y - y_hat).^2);
    ss_tot = sum((y - mean(y)).^2);
    if ss_tot > 0, r2 = 1 - ss_res / ss_tot; else, r2 = NaN; end
    rmse = sqrt(mean((y - y_hat).^2));
end

function [dm, pval] = tPareada(d)
    % t de Student de una muestra sobre las diferencias (solo MATLAB base)
    n = numel(d);  dm = mean(d);
    t = dm / (std(d) / sqrt(n));  df = n - 1;
    pval = betainc(df / (df + t^2), df/2, 0.5);   % p de dos colas
end

function r_ac = periodicidadPPG(x, fs)
    % Periodicidad cardiaca: pico maximo de la autocorrelacion en 0.40-1.25 s,
    % mediana sobre bloques de 10 s (misma logica que Guardar_ProyectoFinal.m)
    x = x(:);
    if numel(x) > 4*fs, x = x(round(0.5*fs)+1 : end-round(0.5*fs)); end
    block_n = 10*fs;  n_blk = floor(numel(x)/block_n);
    if n_blk == 0, n_blk = 1; block_n = numel(x); end
    max_lag = min(round(1.30*fs), block_n-1);
    lag_min = round(0.40*fs); lag_max = round(1.25*fs); lag_ini = round(0.35*fs);
    r_vals = zeros(n_blk, 1);
    for k = 1:n_blk
        blk = x((k-1)*block_n + 1 : k*block_n);
        xc  = blk - mean(blk);
        if sum(xc.^2) <= 0 || max_lag <= lag_ini, continue; end
        [ac, lags] = xcorr(xc, max_lag, 'normalized');
        mask = (lags >= lag_ini) & (lags <= max_lag);
        ac_sub = ac(mask);  lags_sub = lags(mask);
        if numel(ac_sub) < 3, continue; end
        [pks, locs] = findpeaks(ac_sub);
        if isempty(pks), continue; end
        en = (lags_sub(locs) >= lag_min) & (lags_sub(locs) <= lag_max);
        if any(en), r_vals(k) = max(0, max(pks(en))); end
    end
    r_ac = median(r_vals);
end