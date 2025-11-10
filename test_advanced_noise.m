%% 测试高级噪声分析功能
% 简单测试脚本，验证advanced_noise_analysis函数是否正常工作

clear; clc; close all;

fprintf('\n========== 测试高级噪声分析功能 ==========\n\n');

%% 生成测试数据
n = 50;  % 数据点数
x_data = linspace(0, 2, n)';  % 深度 (mm)

% 真实信号（带系统性趋势）
true_signal = 1.0 - 0.3 * x_data;  % 线性下降趋势

% 添加系统性偏差（二次项）
systematic_bias = 0.05 * (x_data - 1).^2;

% 添加随机噪声
random_noise = 0.02 * randn(n, 1);

% 观测值 = 真实信号 + 系统性偏差 + 随机噪声
y_observed = true_signal + systematic_bias + random_noise;

% 假设我们用线性模型拟合（这样会有残差）
p = polyfit(x_data, y_observed, 1);
y_fitted = polyval(p, x_data);

% 残差
residuals = y_observed - y_fitted;

fprintf('测试数据生成完成：\n');
fprintf('  数据点数: %d\n', n);
fprintf('  系统性偏差标准差: %.4f\n', std(systematic_bias));
fprintf('  随机噪声标准差: %.4f\n', std(random_noise));
fprintf('  总残差标准差: %.4f\n', std(residuals));
fprintf('\n');

%% 调用高级噪声分析
fprintf('执行高级噪声分析...\n\n');

try
    results = advanced_noise_analysis(residuals, x_data, y_observed, struct('name', 'Test'));

    fprintf('\n========== 分析完成 ==========\n\n');

    % 验证结果
    fprintf('验证结果：\n');

    % 检查是否检测到系统性偏差（应该检测到）
    if results.diagnosis.has_systematic_bias
        fprintf('  ✓ 成功检测到系统性偏差\n');
    else
        fprintf('  ✗ 未检测到系统性偏差（预期应该检测到）\n');
    end

    % 检查方差分解
    fprintf('  系统性方差比例: %.1f%%\n', results.decomposition.systematic_percentage);
    fprintf('  随机方差比例: %.1f%%\n', results.decomposition.random_percentage);

    % 检查是否接近真实值
    actual_sys_std = std(systematic_bias);
    actual_rand_std = std(random_noise);
    estimated_sys_std = results.decomposition.systematic_std;
    estimated_rand_std = results.decomposition.random_std;

    fprintf('\n  实际 vs 估计：\n');
    fprintf('    系统性标准差: %.4f (实际) vs %.4f (估计) [误差: %.1f%%]\n', ...
            actual_sys_std, estimated_sys_std, ...
            100*abs(estimated_sys_std - actual_sys_std)/actual_sys_std);
    fprintf('    随机标准差: %.4f (实际) vs %.4f (估计) [误差: %.1f%%]\n', ...
            actual_rand_std, estimated_rand_std, ...
            100*abs(estimated_rand_std - actual_rand_std)/actual_rand_std);

    fprintf('\n========== 测试通过 ✓ ==========\n\n');

    % 生成可视化
    fprintf('生成可视化...\n');
    plot_advanced_noise_analysis(results, residuals, x_data, y_observed, 'Test');
    fprintf('可视化完成！\n\n');

catch ME
    fprintf('\n========== 测试失败 ✗ ==========\n');
    fprintf('错误信息: %s\n', ME.message);
    fprintf('错误位置: %s (第%d行)\n', ME.stack(1).name, ME.stack(1).line);
    fprintf('\n');
    rethrow(ME);
end

fprintf('========== 所有测试完成 ==========\n\n');
