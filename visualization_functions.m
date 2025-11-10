%% ========================================================================
%  可视化函数模块 - 包含所有可视化函数
%  文件名: visualization_functions.m
%  
%  包含函数:
%    1. plot_L_curve
%    2. plot_denoise_comparison_all
%    3. plot_optimal_denoise_detail
%    4. plot_residual_analysis
%    5. plot_noise_estimation_summary
%    6. plot_final_denoise_comparison (新增 - 3×5布局，1:1比例)
% =========================================================================


%% ========== 新增函数：plot_final_denoise_comparison ==========
function fig = plot_final_denoise_comparison(datasets, optimal_result, noise_estimate)
% PLOT_FINAL_DENOISE_COMPARISON 最终去噪对比图（3×5布局，1:1比例）
%
% 输入:
%   datasets - 数据集数组（15个）
%   optimal_result - 最优去噪结果
%   noise_estimate - 噪声估计值

n_datasets = length(datasets);

% 创建3×5布局的figure，每个子图1:1比例
fig = figure('Position', [50, 50, 2000, 1200], 'Color', 'w');

for ds_idx = 1:n_datasets
    % 计算子图位置（3行5列）
    row = ceil(ds_idx / 5);
    col = mod(ds_idx - 1, 5) + 1;
    
    % 创建子图（使用subplot，确保1:1比例）
    subplot(3, 5, ds_idx);
    
    % 提取数据
    x_orig = datasets(ds_idx).depths;
    C_orig = datasets(ds_idx).exp_values;
    
    mask = optimal_result.dataset_id == ds_idx;
    x_grid = optimal_result.x_grid(mask);
    C_grid = optimal_result.C_denoised(mask);
    
    % 插值到原始测点
    C_denoised_at_orig = interp1(x_grid, C_grid, x_orig, 'pchip');
    
    % 绘图
    hold on;
    
    % 去噪曲线（蓝色粗线）
    plot(x_grid, C_grid, 'b-', 'LineWidth', 2.5);
    
    % 原始测点（红色圆点）
    plot(x_orig, C_orig, 'ro', 'MarkerSize', 7, 'MarkerFaceColor', 'r');
    
    hold off;
    
    % 设置坐标轴（1:1比例）
    axis equal;
    grid on;
    box on;
    
    % 设置合理的坐标范围
    x_range = max(x_orig) - min(x_orig);
    C_range = max(C_orig) - min(C_orig);
    
    xlim([min(x_orig) - 0.05*x_range, max(x_orig) + 0.05*x_range]);
    ylim([min(C_orig) - 0.1*C_range, max(C_orig) + 0.1*C_range]);
    
    % 标签
    xlabel('深度 (mm)', 'FontSize', 9);
    ylabel('碳浓度 (%)', 'FontSize', 9);
    
    % 标题（数据集ID + 工艺名称）
    title(sprintf('%s\n%s', datasets(ds_idx).id, datasets(ds_idx).name), ...
        'FontSize', 10, 'FontWeight', 'bold', 'Interpreter', 'none');
    
    % 计算并显示RMSE
    rmse = sqrt(mean((C_denoised_at_orig - C_orig).^2));
    text(0.98, 0.02, sprintf('RMSE: %.3f', rmse), ...
        'Units', 'normalized', ...
        'HorizontalAlignment', 'right', ...
        'VerticalAlignment', 'bottom', ...
        'FontSize', 8, ...
        'BackgroundColor', [1 1 1 0.7], ...
        'EdgeColor', 'k');
    
    % 第一个子图添加图例
    if ds_idx == 1
        legend('去噪曲线', '原始测点', 'Location', 'northeast', 'FontSize', 8);
    end
end

% 总标题
sgtitle(sprintf('物理引导去噪结果 - 15组工艺对比 (噪声估计: %.2f%%)', noise_estimate*100), ...
    'FontSize', 14, 'FontWeight', 'bold');

end


%% ========== 函数1: plot_L_curve ==========
function fig = plot_L_curve(L_curve_data, corner_idx)
% PLOT_L_CURVE 绘制L曲线及拐点分析

fig = figure('Position', [100, 100, 1400, 500]);

L_physics = [L_curve_data.L_physics];
L_data = [L_curve_data.L_data];
ratios = [L_curve_data.ratio];

% 子图1: L曲线（线性坐标）
subplot(1, 3, 1);
hold on;
plot(L_physics, L_data, 'b-o', 'LineWidth', 2, 'MarkerSize', 8);
plot(L_physics(corner_idx), L_data(corner_idx), 'r*', 'MarkerSize', 20, 'LineWidth', 2);
hold off;
grid on; box on;
xlabel('物理损失 (L_{physics})', 'FontSize', 12);
ylabel('数据损失 (L_{data})', 'FontSize', 12);
title('L曲线 - 线性坐标', 'FontSize', 13, 'FontWeight', 'bold');
legend('L曲线', sprintf('拐点 (α/β=%.3f)', ratios(corner_idx)), 'Location', 'best');

% 子图2: L曲线（对数坐标）
subplot(1, 3, 2);
hold on;
loglog(L_physics, L_data, 'b-o', 'LineWidth', 2, 'MarkerSize', 8);
loglog(L_physics(corner_idx), L_data(corner_idx), 'r*', 'MarkerSize', 20, 'LineWidth', 2);
hold off;
grid on; box on;
xlabel('物理损失 (log)', 'FontSize', 12);
ylabel('数据损失 (log)', 'FontSize', 12);
title('L曲线 - 对数坐标', 'FontSize', 13, 'FontWeight', 'bold');

% 子图3: 曲率分析
subplot(1, 3, 3);
curvature = compute_curvature(L_physics, L_data);
hold on;
plot(1:length(curvature), curvature, 'g-o', 'LineWidth', 2, 'MarkerSize', 8);
plot(corner_idx, curvature(corner_idx), 'r*', 'MarkerSize', 20, 'LineWidth', 2);
hold off;
grid on; box on;
xlabel('索引', 'FontSize', 12);
ylabel('曲率', 'FontSize', 12);
title('曲率分析', 'FontSize', 13, 'FontWeight', 'bold');
xticks(1:length(ratios));
xticklabels(arrayfun(@(x) sprintf('%.3f', x), ratios, 'UniformOutput', false));
xtickangle(45);

sgtitle('L曲线分析 - 寻找最优权重', 'FontSize', 15, 'FontWeight', 'bold');

end


%% ========== 函数2: plot_denoise_comparison_all ==========
function fig = plot_denoise_comparison_all(datasets, L_curve_data, corner_idx)
% PLOT_DENOISE_COMPARISON_ALL 对比不同权重下的去噪效果

fig = figure('Position', [50, 50, 1800, 1000]);

n_datasets = length(datasets);
n_ratios = length(L_curve_data);

% 选择几个代表性的权重
selected_indices = [1, round(n_ratios/3), round(2*n_ratios/3), corner_idx, n_ratios];
selected_indices = unique(selected_indices);

for ds_idx = 1:n_datasets
    subplot(n_datasets, 1, ds_idx);
    
    hold on;
    
    % 原始数据
    plot(datasets(ds_idx).depths, datasets(ds_idx).exp_values, 'ko', ...
        'MarkerSize', 8, 'MarkerFaceColor', 'k', 'DisplayName', '原始数据');
    
    % 不同权重的去噪结果
    colors = lines(length(selected_indices));
    for i = 1:length(selected_indices)
        idx = selected_indices(i);
        result = L_curve_data(idx);
        
        mask = result.dataset_id == ds_idx;
        x_grid = result.x_grid(mask);
        C_grid = result.C_denoised(mask);
        
        if idx == corner_idx
            plot(x_grid, C_grid, '-', 'Color', colors(i,:), 'LineWidth', 3, ...
                'DisplayName', sprintf('α/β=%.3f (最优)', result.ratio));
        else
            plot(x_grid, C_grid, '--', 'Color', colors(i,:), 'LineWidth', 1.5, ...
                'DisplayName', sprintf('α/β=%.3f', result.ratio));
        end
    end
    
    hold off;
    grid on; box on;
    xlabel('深度 (mm)', 'FontSize', 10);
    ylabel('碳浓度 (%)', 'FontSize', 10);
    title(sprintf('%s - %s', datasets(ds_idx).id, datasets(ds_idx).name), ...
        'FontSize', 11, 'FontWeight', 'bold', 'Interpreter', 'none');
    legend('Location', 'northeast', 'FontSize', 8);
end

sgtitle('不同权重下的去噪对比', 'FontSize', 15, 'FontWeight', 'bold');

end


%% ========== 函数3: plot_optimal_denoise_detail ==========
function fig = plot_optimal_denoise_detail(datasets, optimal_result)
% PLOT_OPTIMAL_DENOISE_DETAIL 最优去噪结果的详细对比

fig = figure('Position', [100, 100, 1600, 500]);

n_datasets = length(datasets);

for ds_idx = 1:n_datasets
    subplot(1, n_datasets, ds_idx);
    
    x_orig = datasets(ds_idx).depths;
    C_orig = datasets(ds_idx).exp_values;
    
    mask = optimal_result.dataset_id == ds_idx;
    x_grid = optimal_result.x_grid(mask);
    C_grid = optimal_result.C_denoised(mask);
    
    C_denoised_at_orig = interp1(x_grid, C_grid, x_orig, 'pchip');
    
    hold on;
    
    % 去噪曲线
    plot(x_grid, C_grid, 'b-', 'LineWidth', 2.5, 'DisplayName', '去噪曲线');
    
    % 原始测点
    plot(x_orig, C_orig, 'ro', 'MarkerSize', 10, 'MarkerFaceColor', 'r', ...
        'DisplayName', '原始测点');
    
    % 去噪后的测点
    plot(x_orig, C_denoised_at_orig, 'gs', 'MarkerSize', 8, 'MarkerFaceColor', 'g', ...
        'DisplayName', '去噪后测点');
    
    % 误差棒
    for i = 1:length(x_orig)
        plot([x_orig(i), x_orig(i)], [C_orig(i), C_denoised_at_orig(i)], ...
            'k--', 'LineWidth', 1);
    end
    
    hold off;
    grid on; box on;
    xlabel('深度 (mm)', 'FontSize', 11);
    ylabel('碳浓度 (%)', 'FontSize', 11);
    title(sprintf('%s\n%s', datasets(ds_idx).id, datasets(ds_idx).name), ...
        'FontSize', 12, 'FontWeight', 'bold', 'Interpreter', 'none');
    legend('Location', 'best', 'FontSize', 9);
    
    % 计算并显示RMSE
    rmse = sqrt(mean((C_denoised_at_orig - C_orig).^2));
    text(0.98, 0.02, sprintf('RMSE = %.4f', rmse), ...
        'Units', 'normalized', 'HorizontalAlignment', 'right', ...
        'VerticalAlignment', 'bottom', 'FontSize', 9, ...
        'BackgroundColor', [1 1 1 0.8]);
end

sgtitle('最优去噪结果详细对比', 'FontSize', 15, 'FontWeight', 'bold');

end


%% ========== 函数4: plot_residual_analysis ==========
function fig = plot_residual_analysis(residuals, datasets)
% PLOT_RESIDUAL_ANALYSIS 残差分析

fig = figure('Position', [100, 100, 1600, 800]);

% 统计参数
mu = mean(residuals);
sigma = std(residuals);

% 子图1: 残差直方图 + 正态拟合
subplot(2, 3, 1);
histogram(residuals, 20, 'Normalization', 'pdf', 'FaceColor', [0.3 0.6 0.9]);
hold on;
x_fit = linspace(min(residuals), max(residuals), 100);
y_fit = normpdf(x_fit, mu, sigma);
plot(x_fit, y_fit, 'r-', 'LineWidth', 2);
xline(0, 'k--', 'LineWidth', 1.5);
xline(mu, 'r--', 'LineWidth', 1.5);
hold off;
grid on; box on;
xlabel('残差 (%)', 'FontSize', 11);
ylabel('概率密度', 'FontSize', 11);
title('残差分布', 'FontSize', 12, 'FontWeight', 'bold');
legend('残差', '正态拟合', 'Location', 'best');
text(0.05, 0.95, sprintf('μ = %.4f\nσ = %.4f', mu, sigma), ...
    'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', 9);

% 子图2: Q-Q图
subplot(2, 3, 2);
qqplot(residuals);
grid on;
title('Q-Q图 (正态性检验)', 'FontSize', 12, 'FontWeight', 'bold');

% 子图3: 残差序列
subplot(2, 3, 3);
plot(1:length(residuals), residuals, 'bo', 'MarkerSize', 6);
hold on;
yline(0, 'k-', 'LineWidth', 1.5);
yline(2*sigma, 'r--', 'LineWidth', 1);
yline(-2*sigma, 'r--', 'LineWidth', 1);
hold off;
grid on; box on;
xlabel('测点索引', 'FontSize', 11);
ylabel('残差 (%)', 'FontSize', 11);
title('残差序列', 'FontSize', 12, 'FontWeight', 'bold');
legend('残差', '零线', '±2σ', 'Location', 'best');

% 子图4: 残差vs深度
subplot(2, 3, 4);
all_depths = [];
for i = 1:length(datasets)
    all_depths = [all_depths; datasets(i).depths(:)];
end
scatter(all_depths, residuals, 60, 'b', 'filled', 'MarkerFaceAlpha', 0.6);
hold on;
yline(0, 'k-', 'LineWidth', 1.5);
hold off;
grid on; box on;
xlabel('深度 (mm)', 'FontSize', 11);
ylabel('残差 (%)', 'FontSize', 11);
title('残差 vs 深度', 'FontSize', 12, 'FontWeight', 'bold');

% 子图5: 残差vs碳浓度
subplot(2, 3, 5);
all_C = [];
for i = 1:length(datasets)
    all_C = [all_C; datasets(i).exp_values(:)];
end
scatter(all_C, residuals, 60, 'r', 'filled', 'MarkerFaceAlpha', 0.6);
hold on;
yline(0, 'k-', 'LineWidth', 1.5);
hold off;
grid on; box on;
xlabel('碳浓度 (%)', 'FontSize', 11);
ylabel('残差 (%)', 'FontSize', 11);
title('残差 vs 碳浓度', 'FontSize', 12, 'FontWeight', 'bold');

% 子图6: 绝对残差vs碳浓度
subplot(2, 3, 6);
scatter(all_C, abs(residuals), 60, 'g', 'filled', 'MarkerFaceAlpha', 0.6);
hold on;
p = polyfit(all_C, abs(residuals), 1);
x_trend = linspace(min(all_C), max(all_C), 100);
y_trend = polyval(p, x_trend);
plot(x_trend, y_trend, 'k--', 'LineWidth', 2);
hold off;
grid on; box on;
xlabel('碳浓度 (%)', 'FontSize', 11);
ylabel('|残差| (%)', 'FontSize', 11);
title('绝对残差 vs 碳浓度', 'FontSize', 12, 'FontWeight', 'bold');
legend('|残差|', '趋势线', 'Location', 'best');

sgtitle('残差分析 - 噪声特征诊断', 'FontSize', 15, 'FontWeight', 'bold');

end


%% ========== 函数5: plot_noise_estimation_summary ==========
function fig = plot_noise_estimation_summary(L_curve_data, corner_idx, final_noise)
% PLOT_NOISE_ESTIMATION_SUMMARY 噪声估计总结

fig = figure('Position', [100, 100, 1400, 500]);

ratios = [L_curve_data.ratio];
noise_estimates = [L_curve_data.noise_est] * 100;

% 子图1: 噪声估计 vs 权重
subplot(1, 3, 1);
semilogx(ratios, noise_estimates, 'b-o', 'LineWidth', 2, 'MarkerSize', 8);
hold on;
semilogx(ratios(corner_idx), noise_estimates(corner_idx), 'r*', ...
    'MarkerSize', 20, 'LineWidth', 2);
yline(final_noise*100, 'g--', 'LineWidth', 2, 'Label', '最终估计');
hold off;
grid on; box on;
xlabel('α/β (log scale)', 'FontSize', 11);
ylabel('噪声估计 (%)', 'FontSize', 11);
title('噪声估计随权重变化', 'FontSize', 12, 'FontWeight', 'bold');
legend('噪声估计', '拐点', '最终值', 'Location', 'best');

% 子图2: 数据偏差 vs 权重
subplot(1, 3, 2);
data_deviation = sqrt([L_curve_data.L_data]) * 100;
semilogx(ratios, data_deviation, 'm-s', 'LineWidth', 2, 'MarkerSize', 8);
hold on;
semilogx(ratios(corner_idx), data_deviation(corner_idx), 'r*', ...
    'MarkerSize', 20, 'LineWidth', 2);
hold off;
grid on; box on;
xlabel('α/β (log scale)', 'FontSize', 11);
ylabel('数据偏差 (%)', 'FontSize', 11);
title('数据保真度', 'FontSize', 12, 'FontWeight', 'bold');
legend('RMSE', '最优点', 'Location', 'best');

% 子图3: 物理违背 vs 权重
subplot(1, 3, 3);
physics_violation = [L_curve_data.L_physics];
semilogx(ratios, physics_violation, 'c-d', 'LineWidth', 2, 'MarkerSize', 8);
hold on;
semilogx(ratios(corner_idx), physics_violation(corner_idx), 'r*', ...
    'MarkerSize', 20, 'LineWidth', 2);
hold off;
grid on; box on;
xlabel('α/β (log scale)', 'FontSize', 11);
ylabel('物理损失', 'FontSize', 11);
title('物理一致性', 'FontSize', 12, 'FontWeight', 'bold');
legend('物理损失', '最优点', 'Location', 'best');

sgtitle(sprintf('噪声估计总结 - 最终噪声水平: %.2f%%', final_noise*100), ...
    'FontSize', 15, 'FontWeight', 'bold');

end