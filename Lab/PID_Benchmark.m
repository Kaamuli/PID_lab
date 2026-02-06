%% PID Controller Benchmarking Script
% =========================================================================
% This script performs systematic benchmarking of the PID controller
% for the Parrot Mambo quadrotor by testing step responses at various
% magnitudes for each controlled state (x, y, z position and yaw).
%
% WHAT THIS DOES:
%   1. Tests step responses for x, y, z position and yaw angle
%   2. Uses multiple step sizes (small to large) to find nonlinearities
%   3. Computes metrics: rise time, settling time, overshoot, SS error
%   4. Analyzes thrust signals for saturation effects
%   5. Generates plots and exports results to CSV/MAT files
%
% HOW TO USE:
%   1. Make sure you are in the Lab folder
%   2. Run this script: >> PID_Benchmark
%   3. Wait for all tests to complete (may take several minutes)
%   4. Check generated plots and CSV files for results
%
% Author: Auto-generated benchmarking script
% Date: February 2026
% =========================================================================

clear; clc; close all;

%% ==================== CONFIGURATION ====================
% Modify these parameters to customize the benchmarking

% Step sizes to test (start small for linear region, increase to find nonlinearity)
config.step_sizes_position = [0.1, 0.2, 0.3, 0.5, 0.75, 1.0];  % meters
config.step_sizes_yaw = [0.1, 0.2, 0.3, 0.5];  % radians (~6 to ~29 degrees)

% States to benchmark (comment out any you don't want to test)
config.states_to_test = {'x', 'y', 'z', 'yaw'};

% Simulation parameters
config.sim_duration = 20;     % seconds (enough time for settling)
config.step_time = 2;         % time when step occurs (after hover stabilization)
config.Ts = 0.005;            % Sample time (from startVars.m)
config.hover_altitude = -1.0; % NED frame (negative = up)

% Performance metric thresholds
config.settling_threshold = 0.02;  % 2% band for settling time
config.rise_time_low = 0.1;        % 10% of final value
config.rise_time_high = 0.9;       % 90% of final value

% Thrust limits (approximate for Mambo)
config.thrust_max = 0.5;  % N per motor (approximate)

fprintf('╔════════════════════════════════════════════════════════════╗\n');
fprintf('║           PID CONTROLLER BENCHMARKING SCRIPT               ║\n');
fprintf('║         For Parrot Mambo Quadrotor Control Lab             ║\n');
fprintf('╚════════════════════════════════════════════════════════════╝\n\n');

%% ==================== INITIALIZATION ====================
fprintf('[1/5] Initializing...\n');

% Suppress common warnings
warning('off', 'Simulink:VariantAdvisorChecks:ObsoleteSlEnvironmentControllerBlockCauseWithArg');
warning('off', 'Simulink:Commands:SimRunRepeatedlyTriggered');

% Initialize results storage
results = struct();
all_responses = struct();

%% ==================== OPEN PROJECT ====================
fprintf('[2/5] Opening PID project...\n');

try
    pidProj = openProject('PID/HoverWithPID.prj');
    fprintf('       Project opened successfully.\n');
catch ME
    error(['Failed to open PID project. Make sure you are in the Lab folder.\n' ...
           'Current folder: %s\nError: %s'], pwd, ME.message);
end

% Backup original command data
if exist('mainModels/cmdData.mat', 'file')
    copyfile('mainModels/cmdData.mat', 'mainModels/cmdData_backup.mat');
    fprintf('       Original cmdData backed up.\n');
end

%% ==================== MAIN BENCHMARKING LOOP ====================
fprintf('[3/5] Running benchmarking tests...\n');
fprintf('       Testing %d states with multiple step sizes each.\n\n', length(config.states_to_test));

total_tests = 0;
for i = 1:length(config.states_to_test)
    if strcmp(config.states_to_test{i}, 'yaw')
        total_tests = total_tests + length(config.step_sizes_yaw);
    else
        total_tests = total_tests + length(config.step_sizes_position);
    end
end
current_test = 0;

figure_counter = 1;

for state_idx = 1:length(config.states_to_test)
    state_name = config.states_to_test{state_idx};
    
    % Select appropriate step sizes
    if strcmp(state_name, 'yaw')
        step_sizes = config.step_sizes_yaw;
        unit_str = 'rad';
    else
        step_sizes = config.step_sizes_position;
        unit_str = 'm';
    end
    
    fprintf('═══════════════════════════════════════════════════════════\n');
    fprintf('  Testing %s Response (units: %s)\n', upper(state_name), unit_str);
    fprintf('═══════════════════════════════════════════════════════════\n');
    
    % Initialize storage for this state
    n_steps = length(step_sizes);
    results.(state_name).step_sizes = step_sizes;
    results.(state_name).rise_time = nan(1, n_steps);
    results.(state_name).settling_time = nan(1, n_steps);
    results.(state_name).overshoot = nan(1, n_steps);
    results.(state_name).steady_state_error = nan(1, n_steps);
    results.(state_name).peak_thrust = nan(1, n_steps);
    results.(state_name).rms_thrust = nan(1, n_steps);
    results.(state_name).saturation_time = nan(1, n_steps);
    
    all_responses.(state_name) = cell(1, n_steps);
    
    % Create figure for this state
    fig = figure(figure_counter);
    figure_counter = figure_counter + 1;
    set(fig, 'Position', [50 + state_idx*30, 50 + state_idx*30, 1400, 900], ...
        'Name', sprintf('%s Step Response Benchmarking', upper(state_name)));
    
    colors = lines(n_steps);
    
    for step_idx = 1:n_steps
        step_size = step_sizes(step_idx);
        current_test = current_test + 1;
        
        fprintf('  [%d/%d] Step = %.2f %s ... ', current_test, total_tests, step_size, unit_str);
        
        % Generate custom command data for this step test
        cmdData = createStepCommand(state_name, step_size, config);
        
        % Save command data (simulation will load this)
        ans_struct.ans = cmdData;
        save('mainModels/cmdData.mat', '-struct', 'ans_struct');
        
        % Configure and run simulation
        simParams.StartTime = "0";
        simParams.StopTime = num2str(config.sim_duration);
        
        try
            simInfo = sim('parrotMinidroneHover', simParams);
            
            % Extract state data
            time = simInfo.estimatedStates.time;
            states = simInfo.estimatedStates.signals.values;
            
            % Extract thrust data
            thrust_time = simInfo.logsout{4}.Values.Time;
            thrust_data = squeeze(simInfo.logsout{4}.Values.Data(3,:,:));
            
            % Get the appropriate state response
            switch state_name
                case 'x'
                    state_data = states(:, 1);
                    target_value = step_size;
                case 'y'
                    state_data = states(:, 2);
                    target_value = step_size;
                case 'z'
                    state_data = states(:, 3);
                    target_value = config.hover_altitude - step_size;
                case 'yaw'
                    state_data = states(:, 6);  % psi is typically index 6
                    target_value = step_size;
            end
            
            % Store raw response for later analysis
            all_responses.(state_name){step_idx} = struct('time', time, 'response', state_data, ...
                'thrust_time', thrust_time, 'thrust', thrust_data);
            
            % Calculate performance metrics
            metrics = computeStepMetrics(time, state_data, target_value, config);
            
            % Calculate thrust metrics
            thrust_metrics = computeThrustMetrics(thrust_time, thrust_data, config);
            
            % Store results
            results.(state_name).rise_time(step_idx) = metrics.rise_time;
            results.(state_name).settling_time(step_idx) = metrics.settling_time;
            results.(state_name).overshoot(step_idx) = metrics.overshoot;
            results.(state_name).steady_state_error(step_idx) = metrics.ss_error;
            results.(state_name).peak_thrust(step_idx) = thrust_metrics.peak;
            results.(state_name).rms_thrust(step_idx) = thrust_metrics.rms_val;
            results.(state_name).saturation_time(step_idx) = thrust_metrics.sat_time;
            
            % Plot state response
            subplot(2, 3, 1);
            hold on;
            plot(time, state_data, 'Color', colors(step_idx,:), 'LineWidth', 1.5, ...
                'DisplayName', sprintf('%.2f %s', step_size, unit_str));
            
            % Plot individual motor thrusts
            subplot(2, 3, 2);
            hold on;
            total_thrust = sum(thrust_data, 1);
            plot(thrust_time, total_thrust(:), 'Color', colors(step_idx,:), 'LineWidth', 1.5, ...
                'DisplayName', sprintf('%.2f %s', step_size, unit_str));
            
            fprintf('OK (Tr=%.2fs, Ts=%.2fs, OS=%.1f%%)\n', ...
                metrics.rise_time, metrics.settling_time, metrics.overshoot);
            
        catch ME
            fprintf('FAILED: %s\n', ME.message);
        end
    end
    
    % Format the plots for this state
    formatStatePlots(fig, state_name, unit_str, step_sizes, results.(state_name), colors, config);
    
    % Save figure
    saveas(fig, sprintf('PID_Benchmark_%s.png', state_name));
    saveas(fig, sprintf('PID_Benchmark_%s.fig', state_name));
    
    fprintf('\n');
end

%% ==================== RESULTS SUMMARY ====================
fprintf('[4/5] Generating results summary...\n\n');

printResultsSummary(config, results);

%% ==================== NONLINEARITY ANALYSIS ====================
fprintf('\n╔════════════════════════════════════════════════════════════╗\n');
fprintf('║              NONLINEARITY ANALYSIS                         ║\n');
fprintf('╚════════════════════════════════════════════════════════════╝\n\n');

analyzeNonlinearity(config, results);

%% ==================== EXPORT RESULTS ====================
fprintf('\n[5/5] Exporting results...\n');

% Save complete results to MAT file
save('PID_Benchmark_Results.mat', 'results', 'all_responses', 'config');

% Export CSV for each state
for state_idx = 1:length(config.states_to_test)
    state_name = config.states_to_test{state_idx};
    
    T = table(results.(state_name).step_sizes(:), ...
              results.(state_name).rise_time(:), ...
              results.(state_name).settling_time(:), ...
              results.(state_name).overshoot(:), ...
              results.(state_name).steady_state_error(:), ...
              results.(state_name).peak_thrust(:), ...
              results.(state_name).rms_thrust(:), ...
              results.(state_name).saturation_time(:), ...
              'VariableNames', {'StepSize', 'RiseTime_s', 'SettlingTime_s', 'Overshoot_pct', ...
                               'SteadyStateError', 'PeakThrust_N', 'RMSThrust_N', 'SaturationTime_s'});
    
    writetable(T, sprintf('PID_Benchmark_%s.csv', state_name));
end

% Create summary CSV with best linear operating region
createSummaryCSV(config, results);

fprintf('\n  Output files created:\n');
fprintf('    • PID_Benchmark_Results.mat  - Complete MATLAB data\n');
fprintf('    • PID_Benchmark_x.csv        - X position metrics\n');
fprintf('    • PID_Benchmark_y.csv        - Y position metrics\n');
fprintf('    • PID_Benchmark_z.csv        - Z position metrics\n');
fprintf('    • PID_Benchmark_yaw.csv      - Yaw angle metrics\n');
fprintf('    • PID_Benchmark_Summary.csv  - Overall summary\n');
fprintf('    • PID_Benchmark_*.png/.fig   - Plots for each state\n');

%% ==================== CLEANUP ====================
% Restore original command data
if exist('mainModels/cmdData_backup.mat', 'file')
    copyfile('mainModels/cmdData_backup.mat', 'mainModels/cmdData.mat');
    fprintf('\n  Original cmdData restored.\n');
end

% Close project
close(pidProj);

fprintf('\n╔════════════════════════════════════════════════════════════╗\n');
fprintf('║            BENCHMARKING COMPLETE!                          ║\n');
fprintf('║   Check the generated files and figures for your results   ║\n');
fprintf('╚════════════════════════════════════════════════════════════╝\n');

%% ================== LOCAL FUNCTIONS ==================

function cmdData = createStepCommand(state_name, step_size, config)
    % Creates step reference command for the specified state
    
    t = (0:config.Ts:config.sim_duration)';
    n = length(t);
    
    % Initialize references (hover condition)
    x_ref = zeros(n, 1);
    y_ref = zeros(n, 1);
    z_ref = config.hover_altitude * ones(n, 1);  % Hover altitude
    yaw_ref = zeros(n, 1);
    
    % Find step index
    step_idx = find(t >= config.step_time, 1);
    
    % Apply step to appropriate state
    switch state_name
        case 'x'
            x_ref(step_idx:end) = step_size;
        case 'y'
            y_ref(step_idx:end) = step_size;
        case 'z'
            % Going up means more negative z in NED frame
            z_ref(step_idx:end) = config.hover_altitude - step_size;
        case 'yaw'
            yaw_ref(step_idx:end) = step_size;
    end
    
    % Create timeseries (matching expected format)
    cmdData = timeseries([x_ref, y_ref, z_ref, yaw_ref], t);
end

function metrics = computeStepMetrics(time, response, target, config)
    % Compute standard step response metrics
    
    metrics = struct('rise_time', NaN, 'settling_time', NaN, ...
                     'overshoot', NaN, 'ss_error', NaN);
    
    % Find step index
    step_idx = find(time >= config.step_time, 1);
    if isempty(step_idx), return; end
    
    t_after = time(step_idx:end) - config.step_time;
    y_after = response(step_idx:end);
    
    % Initial and final values
    y_init = response(step_idx);
    y_final = target;
    step_mag = y_final - y_init;
    
    if abs(step_mag) < 1e-8, return; end
    
    % Normalized response (0 = initial, 1 = target)
    y_norm = (y_after - y_init) / step_mag;
    
    % Rise time (10% to 90%)
    idx_10 = find(y_norm >= 0.1, 1);
    idx_90 = find(y_norm >= 0.9, 1);
    if ~isempty(idx_10) && ~isempty(idx_90)
        metrics.rise_time = t_after(idx_90) - t_after(idx_10);
    end
    
    % Settling time (within 2% of target)
    settled = abs(y_norm - 1) <= config.settling_threshold;
    outside = find(~settled);
    if ~isempty(outside)
        metrics.settling_time = t_after(outside(end)) + config.Ts;
    else
        metrics.settling_time = 0;
    end
    
    % Overshoot
    if step_mag > 0
        peak_val = max(y_norm);
    else
        peak_val = min(y_norm);
    end
    metrics.overshoot = max(0, (abs(peak_val) - 1) * 100);
    
    % Steady-state error (average of last 2 seconds)
    final_window = t_after >= (t_after(end) - 2);
    if any(final_window)
        ss_val = mean(y_after(final_window));
        metrics.ss_error = abs(y_final - ss_val);
    end
end

function metrics = computeThrustMetrics(time, thrust_data, config)
    % Compute thrust-related metrics
    
    metrics = struct('peak', NaN, 'rms_val', NaN, 'sat_time', NaN);
    
    step_idx = find(time >= config.step_time, 1);
    if isempty(step_idx), return; end
    
    thrust_after = thrust_data(:, step_idx:end);
    
    % Total thrust (sum of all motors)
    total_thrust = sum(abs(thrust_after), 1);
    
    metrics.peak = max(total_thrust);
    metrics.rms_val = sqrt(mean(total_thrust.^2));
    
    % Saturation time (any motor near limit)
    dt = time(2) - time(1);
    saturated = any(abs(thrust_after) >= 0.95 * config.thrust_max, 1);
    metrics.sat_time = sum(saturated) * dt;
end

function formatStatePlots(fig, state_name, unit_str, step_sizes, state_results, colors, config)
    % Format all subplots for a state's figure
    
    figure(fig);
    
    % State response subplot
    subplot(2, 3, 1);
    xlabel('Time (s)', 'FontSize', 11);
    ylabel(sprintf('%s Response', upper(state_name)), 'FontSize', 11);
    title(sprintf('%s Step Response for Various Step Sizes', upper(state_name)), 'FontSize', 12);
    legend('Location', 'southeast', 'FontSize', 9);
    grid on;
    xline(config.step_time, 'k--', 'LineWidth', 1);
    xlim([0 config.sim_duration]);
    
    % Thrust response subplot
    subplot(2, 3, 2);
    xlabel('Time (s)', 'FontSize', 11);
    ylabel('Total Thrust (N)', 'FontSize', 11);
    title('Total Thrust vs Time', 'FontSize', 12);
    legend('Location', 'northeast', 'FontSize', 9);
    grid on;
    xline(config.step_time, 'k--', 'LineWidth', 1);
    xlim([0 config.sim_duration]);
    
    % Rise time vs step size
    subplot(2, 3, 3);
    bar(step_sizes, state_results.rise_time, 'FaceColor', [0.3 0.6 0.9]);
    xlabel(sprintf('Step Size (%s)', unit_str), 'FontSize', 11);
    ylabel('Rise Time (s)', 'FontSize', 11);
    title('Rise Time vs Step Size', 'FontSize', 12);
    grid on;
    
    % Settling time vs step size
    subplot(2, 3, 4);
    bar(step_sizes, state_results.settling_time, 'FaceColor', [0.9 0.6 0.3]);
    xlabel(sprintf('Step Size (%s)', unit_str), 'FontSize', 11);
    ylabel('Settling Time (s)', 'FontSize', 11);
    title('Settling Time vs Step Size', 'FontSize', 12);
    grid on;
    
    % Overshoot vs step size
    subplot(2, 3, 5);
    bar(step_sizes, state_results.overshoot, 'FaceColor', [0.8 0.3 0.3]);
    xlabel(sprintf('Step Size (%s)', unit_str), 'FontSize', 11);
    ylabel('Overshoot (%)', 'FontSize', 11);
    title('Overshoot vs Step Size', 'FontSize', 12);
    grid on;
    
    % Combined metrics plot
    subplot(2, 3, 6);
    yyaxis left;
    plot(step_sizes, state_results.peak_thrust, 'b-o', 'LineWidth', 2, 'MarkerFaceColor', 'b');
    ylabel('Peak Thrust (N)', 'FontSize', 11);
    yyaxis right;
    plot(step_sizes, state_results.saturation_time, 'r-s', 'LineWidth', 2, 'MarkerFaceColor', 'r');
    ylabel('Saturation Time (s)', 'FontSize', 11);
    xlabel(sprintf('Step Size (%s)', unit_str), 'FontSize', 11);
    title('Thrust Characteristics', 'FontSize', 12);
    legend('Peak Thrust', 'Saturation Time', 'Location', 'northwest');
    grid on;
    
    sgtitle(sprintf('%s Benchmarking Results', upper(state_name)), 'FontSize', 14, 'FontWeight', 'bold');
end

function printResultsSummary(config, results)
    % Print formatted results table
    
    fprintf('╔════════════════════════════════════════════════════════════════════════════════╗\n');
    fprintf('║                    PID BENCHMARKING RESULTS SUMMARY                            ║\n');
    fprintf('╚════════════════════════════════════════════════════════════════════════════════╝\n\n');
    
    for state_idx = 1:length(config.states_to_test)
        state_name = config.states_to_test{state_idx};
        
        if strcmp(state_name, 'yaw')
            unit_str = 'rad';
        else
            unit_str = 'm';
        end
        
        fprintf('┌─────────────────────────────────────────────────────────────────────────────────┐\n');
        fprintf('│  %s RESPONSE METRICS                                                           \n', upper(state_name));
        fprintf('├─────────────┬───────────┬────────────┬───────────┬────────────┬────────────────┤\n');
        fprintf('│ Step (%4s) │ Rise (s)  │ Settle (s) │  OS (%%)   │  SS Error  │ Peak Thrust(N) │\n', unit_str);
        fprintf('├─────────────┼───────────┼────────────┼───────────┼────────────┼────────────────┤\n');
        
        for i = 1:length(results.(state_name).step_sizes)
            fprintf('│ %11.2f │ %9.3f │ %10.3f │ %9.2f │ %10.4f │ %14.4f │\n', ...
                results.(state_name).step_sizes(i), ...
                results.(state_name).rise_time(i), ...
                results.(state_name).settling_time(i), ...
                results.(state_name).overshoot(i), ...
                results.(state_name).steady_state_error(i), ...
                results.(state_name).peak_thrust(i));
        end
        fprintf('└─────────────┴───────────┴────────────┴───────────┴────────────┴────────────────┘\n\n');
    end
end

function analyzeNonlinearity(config, results)
    % Analyze results for signs of nonlinearity
    
    for state_idx = 1:length(config.states_to_test)
        state_name = config.states_to_test{state_idx};
        
        step_sizes = results.(state_name).step_sizes;
        rise_times = results.(state_name).rise_time;
        sat_times = results.(state_name).saturation_time;
        overshoots = results.(state_name).overshoot;
        
        if strcmp(state_name, 'yaw')
            unit_str = 'rad';
        else
            unit_str = 'm';
        end
        
        fprintf('  %s Analysis:\n', upper(state_name));
        
        % Check for nonlinearity indicators
        nonlin_indicators = [];
        
        % 1. Check if rise time increases significantly with step size
        if length(rise_times) >= 3
            rt_ratio = rise_times(end) / rise_times(1);
            if rt_ratio > 1.5
                nonlin_indicators = [nonlin_indicators, 1];
                fprintf('    ⚠ Rise time increases %.1fx from smallest to largest step\n', rt_ratio);
            end
        end
        
        % 2. Check for saturation
        sat_idx = find(sat_times > 0.05, 1);
        if ~isempty(sat_idx)
            nonlin_indicators = [nonlin_indicators, sat_idx];
            fprintf('    ⚠ Thrust saturation detected starting at step size %.2f %s\n', ...
                step_sizes(sat_idx), unit_str);
        end
        
        % 3. Check for significant overshoot changes
        os_range = max(overshoots) - min(overshoots);
        if os_range > 10
            fprintf('    ⚠ Overshoot varies by %.1f%% across step sizes\n', os_range);
        end
        
        % Recommendation
        if ~isempty(nonlin_indicators)
            safe_idx = max(1, min(nonlin_indicators) - 1);
            fprintf('    ✓ RECOMMENDED LINEAR RANGE: step size ≤ %.2f %s\n\n', ...
                step_sizes(safe_idx), unit_str);
        else
            fprintf('    ✓ Response appears linear across all tested step sizes\n\n');
        end
    end
end

function createSummaryCSV(config, results)
    % Create overall summary CSV
    
    summary_data = {};
    row = 1;
    
    for state_idx = 1:length(config.states_to_test)
        state_name = config.states_to_test{state_idx};
        
        % Find typical/best metrics (using smallest step as "linear" reference)
        summary_data{row, 1} = state_name;
        summary_data{row, 2} = results.(state_name).step_sizes(1);
        summary_data{row, 3} = mean(results.(state_name).rise_time, 'omitnan');
        summary_data{row, 4} = mean(results.(state_name).settling_time, 'omitnan');
        summary_data{row, 5} = mean(results.(state_name).overshoot, 'omitnan');
        summary_data{row, 6} = mean(results.(state_name).steady_state_error, 'omitnan');
        
        % Find where nonlinearity starts
        sat_idx = find(results.(state_name).saturation_time > 0.05, 1);
        if isempty(sat_idx)
            summary_data{row, 7} = results.(state_name).step_sizes(end);
        else
            summary_data{row, 7} = results.(state_name).step_sizes(max(1, sat_idx-1));
        end
        
        row = row + 1;
    end
    
    T = cell2table(summary_data, 'VariableNames', ...
        {'State', 'SmallestStepTested', 'MeanRiseTime_s', 'MeanSettlingTime_s', ...
         'MeanOvershoot_pct', 'MeanSSError', 'RecommendedMaxStep'});
    
    writetable(T, 'PID_Benchmark_Summary.csv');
end
