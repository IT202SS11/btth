CREATE TABLE Medicines (
    medicine_id INT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    price DECIMAL(15,2) NOT NULL,
    stock INT NOT NULL
);

CREATE TABLE Patient_Invoices (
    patient_id INT PRIMARY KEY,
    total_due DECIMAL(15,2) NOT NULL DEFAULT 0
);

INSERT INTO Medicines (medicine_id, name, price, stock) VALUES
(1, 'Amoxicillin', 10000, 20),
(2, 'Paracetamol', 5000, 10),
(3, 'Vitamin C', 2000, 5);

INSERT INTO Patient_Invoices (patient_id, total_due) VALUES
(101, 0),
(102, 15000),
(103, 3000);

DELIMITER $$

CREATE PROCEDURE ProcessPrescription(
    IN p_patient_id INT,
    IN p_medicine_id INT,
    IN p_quantity INT,
    IN p_discount_code VARCHAR(50),
    OUT o_status_message VARCHAR(255)
)
BEGIN
    DECLARE v_unit_price DECIMAL(15,2) DEFAULT 0;
    DECLARE v_current_stock INT DEFAULT 0;
    DECLARE v_subtotal DECIMAL(15,2) DEFAULT 0;
    DECLARE v_discount_amount DECIMAL(15,2) DEFAULT 0;
    DECLARE v_final_amount DECIMAL(15,2) DEFAULT 0;
    DECLARE v_current_due DECIMAL(15,2) DEFAULT 0;
    DECLARE v_normalized_discount_code VARCHAR(50);

    SET v_normalized_discount_code = UPPER(TRIM(COALESCE(p_discount_code, '')));

    -- Kiểm tra đầu vào cơ bản
    IF p_patient_id IS NULL
       OR p_medicine_id IS NULL
       OR p_quantity IS NULL
       OR p_quantity <= 0 THEN

        SET o_status_message = 'Thất bại: Dữ liệu đầu vào không hợp lệ';

    ELSE
        START TRANSACTION;

        -- Khóa dòng thuốc để tránh race condition
        SELECT price, stock
        INTO v_unit_price, v_current_stock
        FROM Medicines
        WHERE medicine_id = p_medicine_id
        FOR UPDATE;

        -- Không tìm thấy thuốc
        IF v_unit_price IS NULL THEN
            ROLLBACK;
            SET o_status_message = 'Thất bại: Không tìm thấy thuốc';

        -- Không đủ tồn kho
        ELSEIF v_current_stock < p_quantity THEN
            ROLLBACK;
            SET o_status_message = 'Thất bại: Kho không đủ thuốc';

        ELSE
            -- Tính toán tiền
            SET v_subtotal = p_quantity * v_unit_price;

            IF v_normalized_discount_code = 'NV-RIKKEI' THEN
                SET v_discount_amount = v_subtotal * 0.5;
            ELSE
                SET v_discount_amount = 0;
            END IF;

            SET v_final_amount = v_subtotal - v_discount_amount;

            -- Khóa invoice của bệnh nhân
            SELECT total_due
            INTO v_current_due
            FROM Patient_Invoices
            WHERE patient_id = p_patient_id
            FOR UPDATE;

            IF v_current_due IS NULL THEN
                ROLLBACK;
                SET o_status_message = 'Thất bại: Không tìm thấy bệnh nhân';
            ELSE
                -- Cập nhật tồn kho
                UPDATE Medicines
                SET stock = stock - p_quantity
                WHERE medicine_id = p_medicine_id;

                -- Cộng dồn tổng nợ
                UPDATE Patient_Invoices
                SET total_due = total_due + v_final_amount
                WHERE patient_id = p_patient_id;

                COMMIT;
                SET o_status_message = 'Thành công: Đã xử lý đơn thuốc';
            END IF;
        END IF;
    END IF;
END$$

DELIMITER ;

CALL ProcessPrescription(101, 1, 2, NULL, @msg);
SELECT @msg;

CALL ProcessPrescription(102, 2, 3, 'NV-RIKKEI', @msg);
SELECT @msg;

CALL ProcessPrescription(103, 3, 10, NULL, @msg);
SELECT @msg;