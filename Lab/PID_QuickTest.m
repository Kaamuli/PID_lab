%% PID Quick Test Script
% =========================================================================
% A simpler script to run individual step tests for debugging or
% quick analysis. Use this if you want to test specific scenarios.
%
% HOW TO USE:
%   1. Modify the test parameters below
%   2. Run this script
%   3. View the response plots
% =========================================================================

clear; clc; close all;

%% ==================== TEST PARAMETERS ====================
% Modify these to run specific tests

test_state = 'x';        % Options: 'x', 'y', 'z', 'yaw'
test_step_size = 0.3;    % Step magnitude (meters for position, radians for yaw)
sim_duration = 15;       % Simulation time in seconds
step_time = 2;           % When the step occurs

%% ==================== RUN TEST ====================
fprintf('Running %s step test with step size = %.2f...\n', upper(test_state), test_step_size);

% Configuration
Ts = 0.005;
hover_altitude = -1.0;

% Open project
warning('off', 'all');
pidProj = openProject('PID/HoverWithPID.prj');

% Backup original data
if exist('mainModels/cmdData.mat', 'file')
    copyfile('mainModels/cmdData.mat', 'mainModels/cmdData_backup.mat');
end

% Generate command
t = (0:Ts:sim_duration)';
n = length(t);
x_ref = zeros(n, 1);
y_ref = zeros(n, 1);
z_ref = hover_altitude * ones(n, 1);
yaw_ref = zeros(n, 1);

step_idx = find(t >= step_time, 1);

switch test_state
    case 'x'
        x_ref(step_idx:end) = test_step_size;
        target = test_step_size;
        state_idx_plot = 1;
    case 'y'
        y_ref(step_idx:end) = test_step_size;
        target = test_step_size;
        state_idx_plot = 2;
    case 'z'
        z_ref(step_idx:end) = hover_altitude - test_step_size;
        target = hover_altitude - test_step_size;
        state_idx_plot = 3;
    case 'yaw'
        yaw_ref(step_idx:end) = test_step_size;
        target = test_step_size;
        state_idx_plot = 6;
end

% Save command
cmdData.ans = timeseries([x_ref, y_ref, z_ref, yaw_ref], t);
save('mainModels/cmdData.mat', '-struct', 'cmdData');

% Run simulation
simParams.StartTime = "0";
simParams.StopTime = num2str(sim_duration);
simInfo = sim('parrotMinidroneHover', simParams);

% Extract data
time = simInfo.estimatedStates.time;
states = simInfo.estimatedStates.signals.values;
thrust_time = simInfo.logsout{4}.Values.Time;
thrust_data = squeeze(simInfo.logsout{4}.Values.Data(3,:,:));

state_response = states(:, state_idx_plot);

%% ==================== CALCULATE METRICS ====================
% Find step index
t_step_idx = find(time >= step_time, 1);
t_after = time(t_step_idx:end) - step_time;
y_after = state_response(t_step_idx:end);

y_init = state_response(t_step_idx);
step_mag = target - y_init;
y_norm = (y_after - y_init) / step_mag;

% Rise time
idx_10 = find(y_norm >= 0.1, 1);
idx_90 = find(y_norm >= 0.9, 1);
if ~isempty(idx_10) && ~isempty(idx_90)
    rise_time = t_after(idx_90) - t_after(idx_10);
else
    rise_time = NaN;
end

% Settling time
settled = abs(y_norm - 1) <= 0.02;
outside = find(~settled);
if ~isempty(outside)
    settling_time = t_after(outside(end)) + Ts;
else
    settling_time = 0;
end

% Overshoot
if step_mag > 0
    peak_val = max(y_norm);
else
    peak_val = min(y_norm);
end
overshoot = max(0, (abs(peak_val) - 1) * 100);

% Steady-state error
final_window = t_after >= (t_after(end) - 2);
ss_val = mean(y_after(final_window));
ss_error = abs(target - ss_val);

%% ==================== PLOT RESULTS ====================
figure('Position', [100, 100, 1200, 600], 'Name', 'Quick Test Results');

% State response
subplot(2, 2, 1);
plot(time, state_response, 'b-', 'LineWidth', 2);
hold on;
yline(target, 'r--', 'LineWidth', 1.5, 'Label', 'Target');
xline(step_time, 'k--', 'LineWidth', 1, 'Label', 'Step');
xlabel('Time (s)');
ylabel(sprintf('%s Response', upper(test_state)));
title(sprintf('%s Step Response (Step = %.2f)', upper(test_state), test_step_size));
grid on;
legend('Response', 'Target', 'Step Time');

% Normalized response
subplot(2, 2, 2);
plot(t_after, y_norm, 'b-', 'LineWidth', 2);
hold on;
yline(1, 'r--', 'LineWidth', 1.5);
yline(0.98, 'g--', 'LineWidth', 1);
yline(1.02, 'g--', 'LineWidth', 1);
yline(0.1, 'k:', 'LineWidth', 1);
yline(0.9, 'k:', 'LineWidth', 1);
xlabel('Time since step (s)');
ylabel('Normalized Response');
title('Normalized Step Response');
grid on;
legend('Response', 'Target', '±2% Band', '', '10%/90% Rise');

% Thrust
subplot(2, 2, 3);
plot(thrust_time, thrust_data(1,:), 'r-', 'LineWidth', 1);
hold on;
plot(thrust_time, thrust_data(2,:), 'g-', 'LineWidth', 1);
plot(thrust_time, thrust_data(3,:), 'b-', 'LineWidth', 1);
plot(thrust_time, thrust_data(4,:), 'm-', 'LineWidth', 1);
xlabel('Time (s)');
ylabel('Thrust (N)');
title('Individual Motor Thrusts');
legend('T1', 'T2', 'T3', 'T4');
grid on;

% Total thrust
subplot(2, 2, 4);
total_thrust = sum(thrust_data, 1);
plot(thrust_time, total_thrust, 'k-', 'LineWidth', 2);
xlabel('Time (s)');
ylabel('Total Thrust (N)');
title('Total Thrust');
grid on;

%% ==================== PRINT RESULTS ====================
fprintf('\n═══════════════════════════════════════════════════════════\n');
fprintf('  RESULTS for %s step = %.2f\n', upper(test_state), test_step_size);
fprintf('═══════════════════════════════════════════════════════════\n');
fprintf('  Rise Time (10%%-90%%):  %.3f s\n', rise_time);
fprintf('  Settling Time (2%%):    %.3f s\n', settling_time);
fprintf('  Overshoot:             %.2f %%\n', overshoot);
fprintf('  Steady-State Error:    %.4f\n', ss_error);
fprintf('  Peak Total Thrust:     %.4f N\n', max(total_thrust));
fprintf('  RMS Total Thrust:      %.4f N\n', rms(total_thrust));
fprintf('═══════════════════════════════════════════════════════════\n');

%% ==================== CLEANUP ====================
% Restore original command data
if exist('mainModels/cmdData_backup.mat', 'file')
    copyfile('mainModels/cmdData_backup.mat', 'mainModels/cmdData.mat');
end

close(pidProj);
fprintf('\nTest complete!\n');
