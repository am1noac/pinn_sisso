function result = physics_guided_denoise_single(datasets, varargin)
% PHYSICS_GUIDED_DENOISE_SINGLE 单次物理引导去噪优化（防过拟合增强版）
%
% 改进：
%   - 方案A：添加Fick参考约束
%   - 方案B：减少网格点数量（40→15）
%   - 增强数据权重，放宽Huber阈值
%
% 输入:
%   datasets - 数据集数组
%   'alpha_beta_ratio' - α/β权重比例
%   'beta_base' - 物理约束基础权重
%   'verbose' - 是否显示详细信息

% 解析输入参数
p = inputParser;
addRequired(p, 'datasets');
addParameter(p, 'alpha_beta_ratio', 1.0);
addParameter(p, 'beta_base', 1.0);
addParameter(p, 'verbose', false);
parse(p, datasets, varargin{:});

datasets = p.Results.datasets;
alpha_beta_ratio = p.Results.alpha_beta_ratio;
beta_base = p.Results.beta_base;
verbose = p.Results.verbose;

%% 1. 准备数据
n_datasets = length(datasets);
all_x = [];
all_C = [];
all_t = [];
all_stage = [];
data_to_dataset_map = [];

for i = 1:n_datasets
    n_points = length(datasets(i).depths);
    all_x = [all_x; datasets(i).depths(:)];
    all_C = [all_C; datasets(i).exp_values(:)];
    all_t = [all_t; ones(n_points, 1) * datasets(i).total_time];
    data_to_dataset_map = [data_to_dataset_map; ones(n_points, 1) * i];
    
    if strcmp(datasets(i).process_type, 'carb_only') || strcmp(datasets(i).process_type, 'pulse')
        all_stage = [all_stage; zeros(n_points, 1)];
    else
        all_stage = [all_stage; ones(n_points, 1)];
    end
end

n_data = length(all_x);

%% 2. 创建优化网格 + Fick参考（方案A+B）
C_init_all = [];
C_fick_ref_all = [];  % 【新增】Fick参考
x_grid_all = [];
t_grid_all = [];
stage_grid_all = [];
dataset_id_all = [];

D_model = fit_simple_D_model(datasets);  % 先拟合D(C)

for i = 1:n_datasets
    x_min = min(datasets(i).depths);
    x_max = max(datasets(i).depths);
    
    % 【修改B】网格从40减少到15
    x_grid = linspace(x_min, x_max, 15)';
    
    % 初始化（插值）
    C_init = interp1(datasets(i).depths, datasets(i).exp_values, x_grid, 'pchip', 'extrap');
    C_init = max(0.1, min(1.5, C_init));
    
    % 【新增A】计算Fick参考解
    C_fick = compute_fick_reference(datasets(i), x_grid, D_model);
    
    t_val = datasets(i).total_time;
    if strcmp(datasets(i).process_type, 'carb_only') || strcmp(datasets(i).process_type, 'pulse')
        stage_val = 0;
    else
        stage_val = 1;
    end
    
    C_init_all = [C_init_all; C_init];
    C_fick_ref_all = [C_fick_ref_all; C_fick];
    x_grid_all = [x_grid_all; x_grid];
    t_grid_all = [t_grid_all; ones(size(x_grid)) * t_val];
    stage_grid_all = [stage_grid_all; ones(size(x_grid)) * stage_val];
    dataset_id_all = [dataset_id_all; ones(size(x_grid)) * i];
end

n_vars = length(C_init_all);

%% 4. 设置优化参数（增强数据权重）
alpha = alpha_beta_ratio * beta_base * 10;  % 【修改3】增加10倍数据权重
beta = beta_base;
gamma = 0.5 * beta_base;
delta = 0.05 * beta_base;
epsilon = 5.0 * beta_base;  % 【新增A】Fick偏离惩罚权重

params.D_model = D_model;
params.C_sat = 1.3;
params.C_fick_ref = C_fick_ref_all;  % 【新增A】传入参考

%% 5. 定义目标函数
objective = @(C_vars) compute_objective_with_fick_ref(C_vars, all_x, all_C, data_to_dataset_map, ...
    x_grid_all, dataset_id_all, n_datasets, alpha, beta, gamma, delta, epsilon, params);

%% 6. 设置约束
lb = zeros(n_vars, 1) + 0.1;
ub = ones(n_vars, 1) * 1.5;

[A, b] = setup_monotonicity_constraints(x_grid_all, dataset_id_all, n_datasets);

%% 7. 优化求解
opts = optimoptions('fmincon', ...
    'Algorithm', 'interior-point', ...
    'Display', 'off', ...
    'MaxIterations', 1000, ...
    'MaxFunctionEvaluations', 20000, ...
    'OptimalityTolerance', 1e-6, ...
    'StepTolerance', 1e-8, ...
    'ConstraintTolerance', 1e-6);

if verbose
    opts.Display = 'iter';
end

[C_opt, fval] = fmincon(objective, C_init_all, A, b, [], [], lb, ub, [], opts);

%% 8. 计算结果
C_denoised_at_data = zeros(n_data, 1);
for i = 1:n_data
    ds_id = data_to_dataset_map(i);
    mask = dataset_id_all == ds_id;
    x_grid_ds = x_grid_all(mask);
    C_opt_ds = C_opt(mask);
    C_denoised_at_data(i) = interp1(x_grid_ds, C_opt_ds, all_x(i), 'pchip');
end

residuals = C_denoised_at_data - all_C;
L_data = mean(residuals.^2);
[~, L_physics, ~, ~, ~, ~] = compute_objective_with_fick_ref(C_opt, all_x, all_C, data_to_dataset_map, ...
    x_grid_all, dataset_id_all, n_datasets, alpha, beta, gamma, delta, epsilon, params);

noise_estimate = std(residuals);

%% 9. 封装结果
result.C_denoised = C_opt;
result.x_grid = x_grid_all;
result.dataset_id = dataset_id_all;
result.C_at_data = C_denoised_at_data;
result.L_data = L_data;
result.L_physics = L_physics;
result.noise_estimate = noise_estimate;
result.residuals = residuals;
result.n_datasets = n_datasets;

end

%% ========== 新增函数：计算Fick参考解 ==========
function C_fick = compute_fick_reference(dataset, x_grid, D_model)
% 计算Fick扩散方程的解析解作为参考

% 获取表面浓度和初始浓度
C_surface = max(dataset.exp_values);
C_core = min(dataset.exp_values);

% 扩散时间
t = dataset.total_time;

% 估算有效扩散系数（使用中间浓度）
C_avg = (C_surface + C_core) / 2;
D_eff = D_model(C_avg);

% Fick解析解：C(x,t) = C_core + (C_surface - C_core) * erfc(x / (2*sqrt(D*t)))
C_fick = zeros(size(x_grid));
for i = 1:length(x_grid)
    x = x_grid(i);
    if t > 0 && D_eff > 0
        eta = x / (2 * sqrt(D_eff * t));
        C_fick(i) = C_core + (C_surface - C_core) * erfc(eta);
    else
        C_fick(i) = C_surface;  % 极短时间，表面浓度
    end
end

% 限制范围
C_fick = max(C_core, min(C_surface, C_fick));

end

%% ========== 修改后的目标函数（加入Fick参考） ==========
function [L, L_phys, L_data_term, L_smooth, L_bc, L_fick_dev] = compute_objective_with_fick_ref(C_vars, ...
    data_x, data_C, data_to_ds_map, grid_x, grid_ds_id, n_ds, ...
    alpha, beta, gamma, delta, epsilon, params)

n_data = length(data_x);

%% 数据保真度
L_data_term = 0;
for i = 1:n_data
    ds_id = data_to_ds_map(i);
    mask = grid_ds_id == ds_id;
    x_grid_ds = grid_x(mask);
    C_grid_ds = C_vars(mask);
    
    C_at_data = interp1(x_grid_ds, C_grid_ds, data_x(i), 'pchip');
    residual = C_at_data - data_C(i);
    
    % 【修改4】放宽Huber阈值
    delta_huber = 0.20;  % 从0.15改为0.20
    L_data_term = L_data_term + huber_loss(residual, delta_huber);
end
L_data_term = L_data_term / n_data;

%% 物理损失（简化的二阶导数约束）
L_phys = 0;
count_phys = 0;

for ds = 1:n_ds
    mask = grid_ds_id == ds;
    x_grid_ds = grid_x(mask);
    C_grid_ds = C_vars(mask);
    
    if length(x_grid_ds) < 3
        continue;
    end
    
    % 二阶导数
    d2C = diff(C_grid_ds, 2);
    L_phys = L_phys + mean(d2C.^2);
    count_phys = count_phys + 1;
end

if count_phys > 0
    L_phys = L_phys / count_phys;
end

%% 【新增A】Fick参考偏离惩罚
L_fick_dev = 0;
C_fick_ref = params.C_fick_ref;

% 允许一定偏离，但不能太大
deviation = C_vars - C_fick_ref;
relative_deviation = deviation ./ (C_fick_ref + 0.1);  % 相对偏离

% 软约束：偏离超过20%才惩罚
threshold = 0.20;
penalty_mask = abs(relative_deviation) > threshold;
if sum(penalty_mask) > 0
    excess_deviation = abs(relative_deviation(penalty_mask)) - threshold;
    L_fick_dev = mean(excess_deviation.^2);
end

%% 边界条件损失
L_bc = 0;
count_bc = 0;

for ds = 1:n_ds
    mask = grid_ds_id == ds;
    x_grid_ds = grid_x(mask);
    C_grid_ds = C_vars(mask);
    
    if length(x_grid_ds) < 2
        continue;
    end
    
    dx = x_grid_ds(2) - x_grid_ds(1);
    surface_gradient = (C_grid_ds(2) - C_grid_ds(1)) / dx;
    
    if abs(surface_gradient) > 2.0
        L_bc = L_bc + (abs(surface_gradient) - 2.0)^2;
        count_bc = count_bc + 1;
    end
end

if count_bc > 0
    L_bc = L_bc / count_bc;
end

%% 平滑性
L_smooth = 0;
count_smooth = 0;

for ds = 1:n_ds
    mask = grid_ds_id == ds;
    C_grid_ds = C_vars(mask);
    
    if length(C_grid_ds) > 2
        d2C = diff(C_grid_ds, 2);
        L_smooth = L_smooth + sum(d2C.^2);
        count_smooth = count_smooth + length(d2C);
    end
end

if count_smooth > 0
    L_smooth = L_smooth / count_smooth;
end

%% 总损失（【新增A】epsilon项）
L = alpha * L_data_term + beta * L_phys + gamma * L_bc + delta * L_smooth + epsilon * L_fick_dev;

end

function h = huber_loss(r, delta)
abs_r = abs(r);
if abs_r <= delta
    h = 0.5 * r^2;
else
    h = delta * (abs_r - 0.5 * delta);
end
end

function [A, b] = setup_monotonicity_constraints(x_grid, ds_id, n_ds)
n_constraints = 0;
for ds = 1:n_ds
    mask = ds_id == ds;
    n_constraints = n_constraints + (sum(mask) - 1);
end

A = zeros(n_constraints, length(x_grid));
b = zeros(n_constraints, 1);

row = 0;
for ds = 1:n_ds
    mask = ds_id == ds;
    indices = find(mask);
    
    for i = 1:length(indices)-1
        row = row + 1;
        A(row, indices(i+1)) = 1;
        A(row, indices(i)) = -1;
        b(row) = 0;
    end
end
end

function D_model = fit_simple_D_model(datasets)
C_samples = [];
D_samples = [];

for i = 1:length(datasets)
    if strcmp(datasets(i).process_type, 'carb_only') || strcmp(datasets(i).process_type, 'pulse')
        depths = datasets(i).depths;
        C_values = datasets(i).exp_values;
        t = datasets(i).total_time;
        C_surface = max(C_values);
        
        for j = 1:length(depths)
            x = depths(j);
            C = C_values(j);
            if x > 0.1 && C > 0.3 && C < C_surface * 0.9
                ratio = C / C_surface;
                if ratio > 0.05 && ratio < 0.95
                    erfcinv_val = erfcinv(ratio);
                    if isfinite(erfcinv_val) && erfcinv_val > 0
                        D_est = (x / (2 * erfcinv_val))^2 / t;
                        if D_est > 1e-7 && D_est < 1e-3
                            C_samples = [C_samples; C];
                            D_samples = [D_samples; D_est];
                        end
                    end
                end
            end
        end
    end
end

if ~isempty(C_samples)
    log_D = log(D_samples);
    p = polyfit(C_samples, log_D, 1);
    beta_fit = p(1);
    D0_fit = exp(p(2));
else
    D0_fit = 1e-5;
    beta_fit = 1.5;
end

D_model = @(C) D0_fit * exp(beta_fit * C);
end